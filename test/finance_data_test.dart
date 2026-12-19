import 'package:finance_tracker/services/local_finance_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finance_tracker/models/finance_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('FinanceData', () {
    test('round trips transactions, categories, and local attachments', () {
      final original = FinanceData(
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
    });

    test('custom subcategories are unique without changing built-in data', () {
      final category = FinanceData.defaultCategories().first;
      final updated = category.withSubcategory('Dining out');
      final unchanged = updated.withSubcategory('dining out');

      expect(updated.subcategories, [...category.subcategories, 'Dining out']);
      expect(unchanged.subcategories, updated.subcategories);
      expect(category.subcategories, isNot(contains('Dining out')));
    });
  });

  test('local store persists a finance snapshot', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final store = LocalFinanceStore(preferences);
    final data = FinanceData.initial().copyWith(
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
  });
}
