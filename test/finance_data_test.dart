import 'package:finance_tracker/services/local_finance_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finance_tracker/models/finance_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('FinanceData', () {
    test('round trips transactions, categories, and local attachments', () {
      final original = FinanceData(
        themeMode: AppThemeMode.dark,
        transactions: [
          FinanceTransaction(
            id: 'tx-1',
            kind: TransactionKind.expense,
            amount: 125.5,
            categoryId: 'expense_food',
            subcategory: 'Groceries',
            description: 'Weekly shop',
            occurredAt: DateTime.utc(2025, 5, 1, 10, 30),
            notes: 'Buy for the week',
            financialGoalId: 'goal-1',
            manualBudgetIds: const ['budget-1'],
            attachments: const [
              AttachmentRef(
                path: '/local/receipt.jpg',
                name: 'receipt.jpg',
                isImage: true,
              ),
            ],
          ),
        ],
        categories: [
          FinanceCategory(
            id: 'custom_1',
            name: 'Pets',
            kind: TransactionKind.expense,
            subcategories: ['Food', 'Vet'],
            iconKey: 'pets',
            subcategoryIconKeys: {'Food': 'groceries', 'Vet': 'health'},
            isCustom: true,
          ),
        ],
        budgets: [
          FinanceBudget(
            id: 'budget-1',
            name: 'Groceries',
            amount: 500,
            type: FinanceBudgetType.expense,
            period: FinanceBudgetPeriod.month,
            startDate: DateTime(2025, 5, 1),
            includedCategoryIds: const ['custom_1'],
          ),
        ],
      );

      final restored = FinanceData.fromJson(original.toJson());
      expect(restored.transactions.single.amount, 125.5);
      expect(
        restored.transactions.single.occurredAt,
        DateTime.utc(2025, 5, 1, 10, 30),
      );
      expect(
        restored.transactions.single.attachments.single.name,
        'receipt.jpg',
      );
      expect(restored.transactions.single.notes, 'Buy for the week');
      expect(restored.transactions.single.financialGoalId, 'goal-1');
      expect(restored.transactions.single.manualBudgetIds, ['budget-1']);
      expect(restored.budgets.single.name, 'Groceries');
      expect(restored.budgets.single.includedCategoryIds, ['custom_1']);
      expect(restored.categories.single.subcategories, ['Food', 'Vet']);
      expect(restored.categories.single.isCustom, isTrue);
      expect(restored.categories.single.iconKey, 'pets');
      expect(
        restored.categories.single.iconKeyForSubcategory('Vet'),
        'health',
      );
      expect(restored.themeMode, AppThemeMode.dark);
    });

    test('round trips loans and pending EMI transaction metadata', () {
      final loan = FinanceLoan(
        id: 'loan-1',
        name: 'Home loan',
        description: 'Family home',
        principal: 90000,
        annualInterestRate: 10.5,
        tenureMonths: 36,
        startDate: DateTime(2026, 1, 5),
        firstEmiDate: DateTime(2026, 2, 5),
        preclosures: [
          LoanPreclosure(
            id: 'preclosure-1',
            amount: 5000,
            date: DateTime(2026, 5, 6),
            adjustment: PreclosureAdjustment.reduceEmi,
          ),
        ],
      );
      final original = FinanceData(
        transactions: [
          FinanceTransaction.create(
            id: 'draft-1',
            kind: TransactionKind.expense,
            amount: loan.emiAmount,
            categoryId: 'expense_loans',
            subcategory: 'EMI',
            description: 'Loan EMI',
            occurredAt: loan.firstEmiDate,
            attachments: const [],
            isDraft: true,
            loanId: loan.id,
            loanInstallmentIndex: 0,
          ),
        ],
        categories: FinanceData.defaultCategories(),
        loans: [loan],
      );

      final restored = FinanceData.fromJson(original.toJson());

      expect(restored.loans.single.toJson(), loan.toJson());
      expect(restored.loans.single.preclosures.single.adjustment,
          PreclosureAdjustment.reduceEmi);
      expect(restored.transactions.single.isDraft, isTrue);
      expect(restored.transactions.single.loanId, loan.id);
      expect(restored.transactions.single.loanInstallmentIndex, 0);
    });

    test('round trips scheduled payments and their draft occurrence metadata',
        () {
      final payment = FinanceScheduledPayment(
        id: 'scheduled-1',
        title: 'Internet',
        amount: 25.5,
        categoryId: 'expense_home',
        subcategory: 'Utilities',
        recurrence: ScheduledPaymentRecurrence.monthly,
        startDate: DateTime(2026, 1, 31),
        nextDueDate: DateTime(2026, 2, 28),
      );
      final original = FinanceData(
        transactions: [
          FinanceTransaction.create(
            id: 'scheduled-draft',
            kind: TransactionKind.expense,
            amount: payment.amount,
            categoryId: payment.categoryId,
            subcategory: payment.subcategory,
            description: payment.title,
            occurredAt: payment.nextDueDate,
            attachments: const [],
            isDraft: true,
            scheduledPaymentId: payment.id,
            scheduledPaymentOccurrence: payment.nextDueDate,
          ),
        ],
        categories: FinanceData.defaultCategories(),
        scheduledPayments: [payment],
      );

      final restored = FinanceData.fromJson(original.toJson());

      expect(restored.scheduledPayments.single.toJson(), payment.toJson());
      expect(
        restored.scheduledPayments.single.recurrence,
        ScheduledPaymentRecurrence.monthly,
      );
      expect(restored.transactions.single.isDraft, isTrue);
      expect(restored.transactions.single.scheduledPaymentId, payment.id);
      expect(
        restored.transactions.single.scheduledPaymentOccurrence,
        payment.nextDueDate,
      );
    });

    test('round trips financial goals and calculates savings progress', () {
      final goal = FinancialGoal(
        id: 'goal-1',
        name: 'First home',
        type: FinancialGoalType.home,
        option: 'Apartment',
        targetAmount: 1000000,
        description: 'Save for a down payment.',
        duration: 2,
        durationUnit: GoalDurationUnit.years,
        startDate: DateTime(2026, 1, 31),
        contributions: [
          FinancialGoalContribution(
            id: 'contribution-1',
            amount: 125000,
            date: DateTime(2026, 2, 1),
          ),
        ],
        aiPlan: 'Save a steady amount each month.',
      );

      final original = FinanceData(
        transactions: const [],
        categories: FinanceData.defaultCategories(),
        financialGoals: [goal],
      );
      final restored = FinanceData.fromJson(original.toJson());
      final savedGoal = restored.financialGoals.single;

      expect(savedGoal.toJson(), goal.toJson());
      expect(savedGoal.savedAmount, 125000);
      expect(savedGoal.remainingAmount, 875000);
      expect(savedGoal.progress, 0.125);
      expect(savedGoal.targetDate, DateTime(2028, 1, 31));
      expect(
          FinanceData.fromJson({
            'transactions': <Object?>[],
            'categories': <Object?>[],
          }).financialGoals,
          isEmpty);
    });

    test('loads legacy loans without name or description fields', () {
      final restored = FinanceLoan.fromJson({
        'id': 'legacy-loan',
        'principal': 12000,
        'annualInterestRate': 0,
        'tenureMonths': 12,
        'startDate': '2026-01-01T00:00:00.000',
        'firstEmiDate': '2026-02-01T00:00:00.000',
      });

      expect(restored.name, 'Loan');
      expect(restored.description, isEmpty);
    });

    test('custom subcategories are unique without changing built-in data', () {
      final category = FinanceData.defaultCategories().first;
      final updated =
          category.withSubcategory('Dining out', iconKey: 'restaurant');
      final unchanged = updated.withSubcategory('dining out');

      expect(updated.subcategories, [...category.subcategories, 'Dining out']);
      expect(updated.iconKeyForSubcategory('Dining out'), 'restaurant');
      expect(unchanged.subcategories, updated.subcategories);
      expect(category.subcategories, isNot(contains('Dining out')));
    });

    test('loads legacy categories without theme or icon metadata', () {
      final restored = FinanceData.fromJson({
        'transactions': <Object?>[],
        'categories': [
          {
            'id': 'expense_food',
            'name': 'Food & dining',
            'kind': 'expense',
            'subcategories': ['Groceries'],
            'isCustom': false,
          },
        ],
      });

      expect(restored.themeMode, AppThemeMode.system);
      expect(restored.categories.single.iconKey, 'food');
      expect(
        restored.categories.single.iconKeyForSubcategory('Groceries'),
        'groceries',
      );
    });

    test('preserves emoji icon values in category JSON', () {
      final category = FinanceCategory(
        id: 'custom_emoji',
        name: 'Garden',
        kind: TransactionKind.expense,
        subcategories: const ['Plants'],
        iconKey: 'emoji:🪴',
        subcategoryIconKeys: const {'Plants': 'emoji:🌱'},
        isCustom: true,
      );

      final restored = FinanceCategory.fromJson(category.toJson());

      expect(restored.iconKey, 'emoji:🪴');
      expect(restored.iconKeyForSubcategory('Plants'), 'emoji:🌱');
    });
  });

  test('local store persists a finance snapshot', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final store = LocalFinanceStore(preferences);
    final data = FinanceData.initial().copyWith(
      themeMode: AppThemeMode.light,
      transactions: [
        FinanceTransaction.create(
          kind: TransactionKind.income,
          amount: 2400,
          categoryId: 'income_work',
          subcategory: 'Salary',
          description: 'Payday',
          occurredAt: DateTime.utc(2025, 6, 1),
          attachments: const [],
        ),
      ],
    );

    await store.save(data);
    final restored = await store.load();

    expect(restored.transactions.single.description, 'Payday');
    expect(restored.categories.length, data.categories.length);
    expect(restored.themeMode, AppThemeMode.light);
  });
}
