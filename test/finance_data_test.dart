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
        principal: 90000,
        annualInterestRate: 10.5,
        tenureMonths: 36,
        startDate: DateTime(2026, 1, 5),
        firstEmiDate: DateTime(2026, 2, 5),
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
      expect(restored.transactions.single.isDraft, isTrue);
      expect(restored.transactions.single.loanId, loan.id);
      expect(restored.transactions.single.loanInstallmentIndex, 0);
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
