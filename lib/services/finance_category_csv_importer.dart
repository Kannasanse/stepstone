import 'package:uuid/uuid.dart';

import '../models/finance_data.dart';
import 'csv_codec.dart';

class FinanceCategoryCsvImportResult {
  const FinanceCategoryCsvImportResult({
    required this.categories,
    required this.addedCategories,
    required this.addedSubcategories,
    required this.ignoredDuplicates,
  });

  final List<FinanceCategory> categories;
  final int addedCategories;
  final int addedSubcategories;
  final int ignoredDuplicates;
}

class FinanceCategoryCsvImporter {
  static FinanceCategoryCsvImportResult importCategories({
    required String csv,
    required List<FinanceCategory> existingCategories,
    required TransactionKind newCategoryKind,
  }) {
    final rows = CsvCodec.decode(csv);
    if (rows.isEmpty) {
      throw const FormatException('The category CSV is empty.');
    }
    final headers = rows.first
        .map((value) => value.trim().toLowerCase().replaceAll(
              RegExp(r'\s+'),
              '',
            ))
        .toList();
    if (headers.length != 2 ||
        !headers.contains('category') ||
        !headers.contains('subcategory')) {
      throw const FormatException(
        'Use exactly two CSV columns: Category and Subcategory.',
      );
    }
    final categoryColumn = headers.indexOf('category');
    final subcategoryColumn = headers.indexOf('subcategory');
    if (rows.length == 1) {
      throw const FormatException('The category CSV has no data rows.');
    }

    var categories = [...existingCategories];
    var addedCategories = 0;
    var addedSubcategories = 0;
    var ignoredDuplicates = 0;
    for (var rowIndex = 1; rowIndex < rows.length; rowIndex++) {
      final row = rows[rowIndex];
      if (row.every((value) => value.trim().isEmpty)) continue;
      if (row.length != 2) {
        throw FormatException(
          'Row ${rowIndex + 1} must contain exactly two columns.',
        );
      }
      final categoryName = row[categoryColumn].trim();
      final subcategoryName = row[subcategoryColumn].trim();
      if (categoryName.isEmpty && subcategoryName.isEmpty) continue;
      if (categoryName.isEmpty || subcategoryName.isEmpty) {
        throw FormatException(
          'Row ${rowIndex + 1} must include both a category and subcategory.',
        );
      }

      var categoryIndex = categories.indexWhere(
        (category) =>
            category.kind == newCategoryKind &&
            category.name.trim().toLowerCase() == categoryName.toLowerCase(),
      );
      if (categoryIndex < 0) {
        categoryIndex = categories.indexWhere(
          (category) =>
              category.name.trim().toLowerCase() == categoryName.toLowerCase(),
        );
      }
      if (categoryIndex < 0) {
        categories = [
          ...categories,
          FinanceCategory(
            id: const Uuid().v4(),
            name: categoryName,
            kind: newCategoryKind,
            subcategories: const [],
            isCustom: true,
          ),
        ];
        categoryIndex = categories.length - 1;
        addedCategories++;
      }

      final category = categories[categoryIndex];
      if (category.subcategories.any(
        (item) => item.trim().toLowerCase() == subcategoryName.toLowerCase(),
      )) {
        ignoredDuplicates++;
        continue;
      }
      final updated = category.withSubcategory(subcategoryName);
      categories = [
        for (var index = 0; index < categories.length; index++)
          if (index == categoryIndex) updated else categories[index],
      ];
      addedSubcategories++;
    }
    if (addedCategories == 0 &&
        addedSubcategories == 0 &&
        ignoredDuplicates == 0) {
      throw const FormatException('The category CSV has no data rows.');
    }

    return FinanceCategoryCsvImportResult(
      categories: List.unmodifiable(categories),
      addedCategories: addedCategories,
      addedSubcategories: addedSubcategories,
      ignoredDuplicates: ignoredDuplicates,
    );
  }
}
