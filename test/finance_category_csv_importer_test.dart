import 'package:finance_tracker/models/finance_data.dart';
import 'package:finance_tracker/services/finance_category_csv_importer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('merges names and subcategories case-insensitively', () {
    final existing = FinanceData.defaultCategories();

    final result = FinanceCategoryCsvImporter.importCategories(
      csv: 'Category,Subcategory\n'
          'food & DINING,groceries\n'
          'Food & Dining,Farmers market\n'
          'New hobby,Reading\n'
          'NEW HOBBY,Books\n'
          'New hobby,reading\n',
      existingCategories: existing,
      newCategoryKind: TransactionKind.income,
    );

    final food = result.categories.singleWhere(
      (category) => category.id == 'expense_food',
    );
    final newCategory = result.categories.singleWhere(
      (category) => category.name == 'New hobby',
    );
    expect(food.kind, TransactionKind.expense);
    expect(food.subcategories, contains('Farmers market'));
    expect(
        food.subcategories.where((item) => item == 'Groceries'), hasLength(1));
    expect(newCategory.kind, TransactionKind.income);
    expect(newCategory.subcategories, ['Reading', 'Books']);
    expect(result.addedCategories, 1);
    expect(result.addedSubcategories, 3);
    expect(result.ignoredDuplicates, 2);
  });

  test('requires exactly the Category and Subcategory columns', () {
    expect(
      () => FinanceCategoryCsvImporter.importCategories(
        csv: 'Category,Subcategory,Type\nFood,Groceries,Expense\n',
        existingCategories: const [],
        newCategoryKind: TransactionKind.expense,
      ),
      throwsFormatException,
    );
  });

  test('rejects incomplete data rows without returning partial changes', () {
    expect(
      () => FinanceCategoryCsvImporter.importCategories(
        csv: 'Category,Subcategory\nFood,Groceries\nMissing,\n',
        existingCategories: FinanceData.defaultCategories(),
        newCategoryKind: TransactionKind.expense,
      ),
      throwsFormatException,
    );
  });
}
