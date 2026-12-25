import 'dart:convert';
import 'dart:io';

import 'package:finance_tracker/models/finance_data.dart';
import 'package:finance_tracker/screens/gemini_chat_screen.dart';
import 'package:finance_tracker/services/gemini_ai_service.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('validates the model before saving the API key', () async {
    final credentials = _MemoryCredentialStore();
    final transport = _FakeGeminiTransport();
    final service = GeminiAiService(
      credentials: credentials,
      transport: transport,
    );

    await service.validateAndSaveApiKey(
      apiKey: 'secret-key',
      model: defaultGeminiModel,
    );

    expect(credentials.value?.apiKey, 'secret-key');
    expect(credentials.value?.model, defaultGeminiModel);
    expect(transport.lastApiKey, 'secret-key');
    expect(transport.lastUri!.query, isEmpty);
    expect(credentials.writeCount, 1);
  });

  test('does not save a key rejected by Gemini', () async {
    final credentials = _MemoryCredentialStore();
    final transport = _FakeGeminiTransport(statusCode: 403);
    final service = GeminiAiService(
      credentials: credentials,
      transport: transport,
    );

    await expectLater(
      service.validateAndSaveApiKey(
        apiKey: 'invalid-key',
        model: defaultGeminiModel,
      ),
      throwsA(isA<GeminiAiException>()),
    );

    expect(credentials.value, isNull);
    expect(credentials.writeCount, 0);
  });

  test('suggests a local category while masking PII and investment labels',
      () async {
    final credentials = _MemoryCredentialStore()
      ..value = const GeminiCredentials(
        apiKey: 'secret-key',
        model: defaultGeminiModel,
      );
    final transport = _FakeGeminiTransport();
    final service = GeminiAiService(
      credentials: credentials,
      transport: transport,
    );
    final food = FinanceCategory(
      id: 'private-food-id',
      name: 'Food & dining',
      kind: TransactionKind.expense,
      subcategories: const ['Groceries'],
    );
    final investments = FinanceCategory(
      id: 'private-investment-id',
      name: 'Investments',
      kind: TransactionKind.expense,
      subcategories: const ['Stocks'],
    );

    final suggestion = await service.suggestTransactionCategory(
      data: FinanceData(
        transactions: const [],
        categories: [food, investments],
      ),
      title: 'Groceries for Alice Smith at alice@example.com',
      kind: TransactionKind.expense,
    );

    final requestText = (((transport.lastBody!['contents'] as List).single
            as Map<String, Object?>)['parts'] as List)
        .single as Map<String, Object?>;
    final prompt = requestText['text'] as String;
    expect(suggestion?.categoryId, 'private-food-id');
    expect(suggestion?.subcategory, 'Groceries');
    expect(prompt, isNot(contains('Alice Smith')));
    expect(prompt, isNot(contains('alice@example.com')));
    expect(prompt, isNot(contains('Investments')));
    expect(prompt, isNot(contains('Stocks')));
    expect(prompt, isNot(contains('private-food-id')));
  });

  test('turns a connection failure into a useful Gemini error', () async {
    final credentials = _MemoryCredentialStore()
      ..value = const GeminiCredentials(
        apiKey: 'secret-key',
        model: defaultGeminiModel,
      );
    final transport =
        _FakeGeminiTransport(error: const SocketException('offline'));
    final service = GeminiAiService(
      credentials: credentials,
      transport: transport,
    );

    await expectLater(
      service.analyzeSpending(
        FinanceData(
          transactions: [
            _transaction(
              id: 'tx-1',
              description: 'Groceries',
              amount: 50,
              occurredAt: DateTime(2026, 1, 10),
            ),
          ],
          categories: FinanceData.defaultCategories(),
        ),
        now: DateTime(2026, 1, 31),
      ),
      throwsA(
        isA<GeminiAiException>().having(
          (error) => error.message,
          'message',
          contains('restricted Wi-Fi'),
        ),
      ),
    );
  });

  test('creates a savings plan with goal details and redacts identifiers',
      () async {
    final credentials = _MemoryCredentialStore()
      ..value = const GeminiCredentials(
        apiKey: 'secret-key',
        model: defaultGeminiModel,
      );
    final transport = _FakeGeminiTransport(
      goalPlanAnswer: '## Monthly plan\nSet aside ₹10,000 each month.',
    );
    final service = GeminiAiService(
      credentials: credentials,
      transport: transport,
    );
    final goal = FinancialGoal(
      id: 'goal-1',
      name: 'A villa for Alice',
      type: FinancialGoalType.home,
      option: 'Villa',
      targetAmount: 120000,
      description:
          'Save toward this goal for Alice. Contact alice@example.com at 9876543210 and address 123 Main Street.',
      duration: 12,
      durationUnit: GoalDurationUnit.months,
      startDate: DateTime(2026, 1, 1),
    );

    final plan = await service.createGoalPlan(
      data: FinanceData.initial(),
      goal: goal,
    );

    final contents = transport.lastBody!['contents'] as List;
    final parts = (contents.single as Map<String, Object?>)['parts'] as List;
    final requestText =
        (parts.single as Map<String, Object?>)['text'] as String;
    final goalData = jsonDecode(requestText.split('Goal details:\n').last)
        as Map<String, Object?>;
    final outgoing = jsonEncode(goalData);
    expect(plan.text, contains('Monthly plan'));
    expect(goalData['goalType'], 'Home');
    expect(goalData['goalOption'], 'Villa');
    expect(goalData['targetAmount'], 120000);
    expect((goalData['targetDuration'] as Map)['unit'], 'months');
    expect(goalData['estimatedMonthlySavingNeeded'], 10000);
    expect(outgoing, isNot(contains('Alice')));
    expect(outgoing, isNot(contains('alice@example.com')));
    expect(outgoing, isNot(contains('9876543210')));
    expect(outgoing, isNot(contains('123 Main Street')));
  });

  test('excludes a custom category even if it reuses a built-in ID', () {
    final customFoodCategory = FinanceCategory(
      id: 'expense_food',
      name: 'Private Investments',
      kind: TransactionKind.expense,
      subcategories: const ['Stocks'],
      isCustom: true,
    );
    final data = FinanceData(
      categories: [
        ...FinanceData.defaultCategories(),
        customFoodCategory,
      ],
      transactions: [
        _transaction(
          id: 'custom-category-transaction',
          description: 'Private investment',
          amount: 100,
          occurredAt: DateTime(2026, 1, 16),
        ),
      ],
    );

    final summary = GeminiAiService.anonymizeExpenses(
      data,
      now: DateTime(2026, 1, 31),
    );

    expect(summary.includedTransactions, 0);
    expect(
      summary.localCategoryLabels.values,
      isNot(contains('Private Investments')),
    );
  });

  test('chat anonymizes app details and masks identifiers in questions',
      () async {
    final credentials = _MemoryCredentialStore()
      ..value = const GeminiCredentials(
        apiKey: 'secret-key',
        model: defaultGeminiModel,
      );
    final transport = _FakeGeminiTransport(
      chatAnswer: 'payment_1 is scheduled in 2026-02.',
    );
    final service = GeminiAiService(
      credentials: credentials,
      transport: transport,
    );
    final data = FinanceData(
      categories: FinanceData.defaultCategories(),
      transactions: [
        _transaction(
          id: 'private-transaction-id',
          description: 'Groceries for Alice Johnson',
          amount: 42,
          occurredAt: DateTime(2026, 1, 16),
        ),
        _transaction(
          id: 'income-transaction-id',
          description: 'Salary details for Alice Johnson',
          amount: 3000,
          occurredAt: DateTime(2026, 1, 17),
          kind: TransactionKind.income,
          categoryId: 'income_work',
        ),
        _transaction(
          id: 'investment-income-id',
          description: 'Dividend payout',
          amount: 9999,
          occurredAt: DateTime(2026, 1, 18),
          kind: TransactionKind.income,
          categoryId: 'income_investments',
          subcategory: 'Dividends',
        ),
      ],
      loans: [
        FinanceLoan(
          id: 'private-loan-id',
          name: 'Alice Johnson home loan',
          description: 'Private address 123 Main Street',
          principal: 10000,
          annualInterestRate: 12,
          tenureMonths: 12,
          startDate: DateTime(2025, 1, 10),
          firstEmiDate: DateTime(2025, 2, 10),
        ),
      ],
      scheduledPayments: [
        FinanceScheduledPayment(
          id: 'private-payment-id',
          title: 'Netflix family account',
          amount: 40,
          categoryId: 'expense_home',
          subcategory: 'Utilities',
          recurrence: ScheduledPaymentRecurrence.monthly,
          startDate: DateTime(2025, 1, 15),
          nextDueDate: DateTime(2026, 2, 15),
        ),
      ],
    );

    final reply = await service.answerQuestion(
      data: data,
      question:
          'What is the upcoming payment for Netflix family account? Contact alice@example.com.',
      now: DateTime(2026, 1, 31),
    );

    expect(reply.declined, isFalse);
    expect(reply.answer, contains('Netflix family account'));
    expect(reply.historyQuestion, contains('payment_1'));
    expect(reply.historyQuestion, contains('[email]'));
    final outgoingRequest = jsonEncode(transport.lastBody);
    for (final privateValue in [
      'Alice Johnson',
      'Private address',
      'Main Street',
      'Netflix family account',
      'private-transaction-id',
      'private-loan-id',
      'private-payment-id',
      'alice@example.com',
      '2026-02-15',
      '9999.0',
    ]) {
      expect(outgoingRequest, isNot(contains(privateValue)));
    }
    expect(outgoingRequest, contains('originalPrincipal'));
    expect(outgoingRequest, contains('monthlyIncome'));
    expect(outgoingRequest, contains('recordedEmiTotal'));
  });

  test('declines unrelated questions without contacting Gemini', () async {
    final credentials = _MemoryCredentialStore()
      ..value = const GeminiCredentials(
        apiKey: 'secret-key',
        model: defaultGeminiModel,
      );
    final transport = _FakeGeminiTransport();
    final service = GeminiAiService(
      credentials: credentials,
      transport: transport,
    );

    final reply = await service.answerQuestion(
      data: FinanceData.initial(),
      question: 'What will the weather be tomorrow?',
      now: DateTime(2026, 1, 31),
    );

    expect(reply.declined, isTrue);
    expect(reply.answer, contains('information saved in Talli'));
    expect(transport.requestCount, 0);
  });

  test('uses the safe decline when Gemini marks a question out of scope',
      () async {
    final credentials = _MemoryCredentialStore()
      ..value = const GeminiCredentials(
        apiKey: 'secret-key',
        model: defaultGeminiModel,
      );
    final transport = _FakeGeminiTransport(chatStatus: 'declined');
    final service = GeminiAiService(
      credentials: credentials,
      transport: transport,
    );

    final reply = await service.answerQuestion(
      data: FinanceData.initial(),
      question: 'How did my spending change?',
      now: DateTime(2026, 1, 31),
    );

    expect(reply.declined, isTrue);
    expect(reply.answer, contains('information saved in Talli'));
  });

  testWidgets('chat suggestion sends a question and renders the reply',
      (tester) async {
    final credentials = _MemoryCredentialStore()
      ..value = const GeminiCredentials(
        apiKey: 'secret-key',
        model: defaultGeminiModel,
      );
    final transport = _FakeGeminiTransport(
      chatAnswer: 'Your recorded income totals ₹3,000 this month.',
    );
    final service = GeminiAiService(
      credentials: credentials,
      transport: transport,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: GeminiChatScreen(
          data: FinanceData.initial(),
          service: service,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('What income did I record?'));
    await tester.pumpAndSettle();

    expect(
      find.text('Your recorded income totals ₹3,000 this month.'),
      findsOneWidget,
    );
    expect(transport.requestCount, 1);
  });

  test('sends only anonymous monthly totals for eligible expenses', () async {
    final credentials = _MemoryCredentialStore()
      ..value = const GeminiCredentials(
        apiKey: 'secret-key',
        model: defaultGeminiModel,
      );
    final transport = _FakeGeminiTransport(
      analysisAnswer: 'Spending in group_1 changed.',
    );
    final service = GeminiAiService(
      credentials: credentials,
      transport: transport,
    );
    final data = FinanceData(
      categories: FinanceData.defaultCategories(),
      transactions: [
        _transaction(
          id: 'private-transaction-id',
          description: 'Groceries for Alice Example',
          amount: 42,
          occurredAt: DateTime(2026, 1, 16),
        ),
        _transaction(
          id: 'investment-transaction-id',
          description: 'Investment account 998877',
          amount: 999,
          occurredAt: DateTime(2026, 1, 17),
        ),
        _transaction(
          id: 'loan-transaction-id',
          description: 'Private monthly payment',
          amount: 888,
          occurredAt: DateTime(2026, 1, 18),
          loanId: 'private-loan-id',
        ),
        _transaction(
          id: 'draft-transaction-id',
          description: 'Unconfirmed grocery draft',
          amount: 777,
          occurredAt: DateTime(2026, 1, 19),
          isDraft: true,
        ),
        _transaction(
          id: 'old-transaction-id',
          description: 'Old expense',
          amount: 666,
          occurredAt: DateTime(2025, 1, 19),
        ),
        _transaction(
          id: 'income-transaction-id',
          description: 'Private salary information',
          amount: 555,
          occurredAt: DateTime(2026, 1, 20),
          kind: TransactionKind.income,
          categoryId: 'income_work',
        ),
      ],
    );

    final result = await service.analyzeSpending(
      data,
      now: DateTime(2026, 1, 31),
    );

    expect(result.summary.includedTransactions, 1);
    expect(result.summary.localCategoryLabels['group_1'], 'Food & dining');
    expect(result.text, contains('Food & dining'));
    final contents = transport.lastBody!['contents'] as List;
    final firstContent = contents.single as Map<String, Object?>;
    final parts = firstContent['parts'] as List;
    final textPart = parts.single as Map<String, Object?>;
    final requestText = textPart['text'] as String;
    final sentData = jsonDecode(requestText.split('\n\nData:\n').last);
    final outgoingBody = jsonEncode(sentData);
    expect(outgoingBody, contains('"month":"2026-01"'));
    expect(outgoingBody, contains('"id":"group_1","amount":42.0'));
    for (final privateValue in [
      'Alice Example',
      'Groceries',
      'private-transaction-id',
      'investment-transaction-id',
      '998877',
      '999.0',
      'private-loan-id',
      '888.0',
      'Unconfirmed grocery draft',
      '777.0',
      'Old expense',
      '666.0',
      'Private salary information',
      '555.0',
      '2026-01-16',
      'Food & dining',
      'expense_food',
    ]) {
      expect(outgoingBody, isNot(contains(privateValue)));
    }
  });
}

FinanceTransaction _transaction({
  required String id,
  required String description,
  required double amount,
  required DateTime occurredAt,
  TransactionKind kind = TransactionKind.expense,
  String categoryId = 'expense_food',
  bool isDraft = false,
  String? loanId,
  String subcategory = 'Groceries',
}) =>
    FinanceTransaction(
      id: id,
      kind: kind,
      amount: amount,
      categoryId: categoryId,
      subcategory: subcategory,
      description: description,
      occurredAt: occurredAt,
      attachments: const [],
      isDraft: isDraft,
      loanId: loanId,
    );

class _MemoryCredentialStore implements GeminiCredentialStore {
  GeminiCredentials? value;
  int writeCount = 0;

  @override
  Future<GeminiCredentials?> read() async => value;

  @override
  Future<void> write(GeminiCredentials credentials) async {
    value = credentials;
    writeCount++;
  }

  @override
  Future<void> delete() async => value = null;
}

class _FakeGeminiTransport implements GeminiApiTransport {
  _FakeGeminiTransport({
    this.statusCode = 200,
    this.chatStatus = 'answered',
    this.chatAnswer = 'Your spending is steady.',
    this.analysisAnswer = 'Spending in group_1 changed.',
    this.goalPlanAnswer = 'Set aside a steady amount each month.',
    this.error,
  });

  final int statusCode;
  final String chatStatus;
  final String chatAnswer;
  final String analysisAnswer;
  final String goalPlanAnswer;
  final String categorySuggestionAnswer =
      '{"categoryId":"category_1","subcategoryId":"subcategory_1"}';
  final Object? error;
  int requestCount = 0;
  Uri? lastUri;
  String? lastApiKey;
  Map<String, Object?>? lastBody;

  @override
  Future<GeminiApiResponse> send({
    required String method,
    required Uri uri,
    required String apiKey,
    Map<String, Object?>? body,
  }) async {
    requestCount++;
    if (error != null) throw error!;
    lastUri = uri;
    lastApiKey = apiKey;
    lastBody = body;
    final responseBody = method == 'GET'
        ? jsonEncode({
            'supportedGenerationMethods': ['generateContent'],
          })
        : body?.containsKey('systemInstruction') == true
            ? jsonEncode({
                'candidates': [
                  {
                    'content': {
                      'parts': [
                        {
                          'text': jsonEncode({
                            'status': chatStatus,
                            'answer': chatAnswer,
                          }),
                        },
                      ],
                    },
                  },
                ],
              })
            : jsonEncode({
                'candidates': [
                  {
                    'content': {
                      'parts': [
                        {
                          'text': body?['contents'] is List &&
                                  jsonEncode(body).contains(
                                    'Suggest the most appropriate existing category',
                                  )
                              ? categorySuggestionAnswer
                              : body?['contents'] is List &&
                                      jsonEncode(body).contains(
                                        'Create a practical, encouraging savings plan',
                                      )
                                  ? goalPlanAnswer
                                  : analysisAnswer,
                        },
                      ],
                    },
                  },
                ],
              });
    return GeminiApiResponse(statusCode: statusCode, body: responseBody);
  }
}
