import 'package:finance_tracker/models/finance_data.dart';
import 'package:finance_tracker/screens/finance_budgets_screen.dart';
import 'package:finance_tracker/services/finance_budget_service.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

FinanceTransaction _transaction({
  required String id,
  required DateTime date,
  TransactionKind kind = TransactionKind.expense,
  String categoryId = 'food',
  List<String> manualBudgetIds = const [],
  bool isDraft = false,
}) =>
    FinanceTransaction.create(
      id: id,
      kind: kind,
      amount: 25,
      categoryId: categoryId,
      subcategory: 'General',
      description: id,
      occurredAt: date,
      attachments: const [],
      manualBudgetIds: manualBudgetIds,
      isDraft: isDraft,
    );

void main() {
  group('FinanceBudget', () {
    test('repeats monthly periods from the start date and clamps month ends',
        () {
      final budget = FinanceBudget(
        id: 'monthly',
        name: 'Monthly',
        amount: 100,
        type: FinanceBudgetType.expense,
        period: FinanceBudgetPeriod.month,
        startDate: DateTime(2025, 1, 31),
      );

      final february = budget.rangeFor(DateTime(2025, 3, 1))!;
      expect(february.start, DateTime(2025, 2, 28));
      expect(february.end, DateTime(2025, 3, 31));
      expect(budget.rangeFor(DateTime(2025, 1, 30)), isNull);
    });

    test('summarizes eligible transactions and permits category override', () {
      final budget = FinanceBudget(
        id: 'food',
        name: 'Food',
        amount: 500,
        type: FinanceBudgetType.expense,
        period: FinanceBudgetPeriod.month,
        startDate: DateTime(2025, 1, 1),
        includedCategoryIds: const ['food'],
        excludedCategoryIds: const ['excluded'],
      );
      final transactions = [
        _transaction(id: 'included', date: DateTime(2025, 1, 4)),
        _transaction(
          id: 'manual',
          date: DateTime(2025, 1, 5),
          categoryId: 'other',
          manualBudgetIds: const ['food'],
        ),
        _transaction(
          id: 'excluded',
          date: DateTime(2025, 1, 6),
          categoryId: 'excluded',
        ),
        _transaction(
          id: 'income',
          date: DateTime(2025, 1, 7),
          kind: TransactionKind.income,
        ),
        _transaction(
          id: 'draft',
          date: DateTime(2025, 1, 8),
          isDraft: true,
        ),
        _transaction(id: 'prior', date: DateTime(2024, 12, 31)),
      ];

      final summary = FinanceBudgetService.summarize(
        budget,
        transactions,
        asOf: DateTime(2025, 1, 20),
      );

      expect(summary.total, 50);
      expect(
        summary.transactions.map((transaction) => transaction.id),
        ['manual', 'included'],
      );
    });

    test('savings budget counts income transactions', () {
      final budget = FinanceBudget(
        id: 'savings',
        name: 'Savings',
        amount: 200,
        type: FinanceBudgetType.savings,
        period: FinanceBudgetPeriod.week,
        startDate: DateTime(2025, 1, 1),
      );

      expect(
        budget.matchesTransaction(
          _transaction(
            id: 'income',
            date: DateTime(2025, 1, 2),
            kind: TransactionKind.income,
          ),
        ),
        isTrue,
      );
      expect(
        budget.matchesTransaction(
          _transaction(id: 'expense', date: DateTime(2025, 1, 2)),
        ),
        isFalse,
      );
    });
  });

  testWidgets('masked budget overview displays percentages, not amounts', (
    tester,
  ) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final budget = FinanceBudget(
      id: 'food',
      name: 'Food',
      amount: 100,
      type: FinanceBudgetType.expense,
      period: FinanceBudgetPeriod.month,
      startDate: today,
    );
    final transaction = _transaction(id: 'lunch', date: today);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FinanceBudgetOverviewCard(
            budgets: [budget],
            transactions: [transaction],
            maskAmounts: true,
            onOpen: (_) {},
            onCreate: () {},
          ),
        ),
      ),
    );

    expect(find.text('25% spent'), findsOneWidget);
    expect(find.textContaining('₹'), findsNothing);
  });
}
