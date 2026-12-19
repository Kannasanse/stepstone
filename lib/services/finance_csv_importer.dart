import 'package:uuid/uuid.dart';

import '../models/finance_data.dart';

class CsvImportException implements Exception {
  const CsvImportException(this.message);

  final String message;

  @override
  String toString() => message;
}

class FinanceCsvImporter {
  static const _maximumRows = 10000;

  static FinanceData importTransactions(String input, FinanceData current) {
    final rows = _parseCsv(input);
    if (rows.isEmpty) {
      throw const CsvImportException('The CSV file is empty.');
    }

    final headers = rows.first.map(_normalizeHeader).toList();
    final dateIndex = _headerIndex(headers, const {
      'date',
      'datetime',
      'transactiondate',
      'transactiondatetime',
    });
    final typeIndex = _headerIndex(headers, const {
      'type',
      'kind',
      'transactiontype',
    });
    final amountIndex = _headerIndex(headers, const {'amount', 'value'});
    final categoryIndex =
        _headerIndex(headers, const {'category', 'categoryname'});
    final subcategoryIndex =
        _headerIndex(headers, const {'subcategory', 'subcategoryname'});
    final timeIndex = _headerIndex(headers, const {'time', 'transactiontime'});
    final descriptionIndex =
        _headerIndex(headers, const {'description', 'details', 'notes'});

    if (dateIndex < 0 ||
        amountIndex < 0 ||
        categoryIndex < 0 ||
        subcategoryIndex < 0) {
      throw const CsvImportException(
        'CSV needs Date, Amount, Category, and Subcategory columns.',
      );
    }

    final categories = [...current.categories];
    final imported = <FinanceTransaction>[];
    for (var rowIndex = 1; rowIndex < rows.length; rowIndex++) {
      final row = rows[rowIndex];
      if (row.every((cell) => cell.trim().isEmpty)) continue;
      if (imported.length >= _maximumRows) {
        throw const CsvImportException(
          'A single import can contain at most 10,000 transactions.',
        );
      }

      String valueAt(int index) =>
          index >= 0 && index < row.length ? row[index].trim() : '';

      try {
        final dateText = valueAt(dateIndex);
        final amountText = valueAt(amountIndex);
        final categoryName = valueAt(categoryIndex);
        final subcategory = valueAt(subcategoryIndex);
        if (dateText.isEmpty ||
            amountText.isEmpty ||
            categoryName.isEmpty ||
            subcategory.isEmpty) {
          throw const FormatException(
            'Date, amount, category, and subcategory are required.',
          );
        }

        final amount = _parseAmount(amountText);
        final kind = _parseKind(valueAt(typeIndex), amount);
        final occurredAt = _parseOccurredAt(
          dateText,
          valueAt(timeIndex),
        );
        final category = _findOrCreateCategory(
          categories,
          kind,
          categoryName,
          subcategory,
        );
        imported.add(
          FinanceTransaction.create(
            kind: kind,
            amount: amount.abs(),
            categoryId: category.id,
            subcategory: subcategory,
            description: valueAt(descriptionIndex),
            occurredAt: occurredAt,
            attachments: const [],
          ),
        );
      } on FormatException catch (error) {
        throw CsvImportException('Row ${rowIndex + 1}: ${error.message}');
      }
    }

    if (imported.isEmpty) {
      throw const CsvImportException('The CSV contains no transactions.');
    }
    return current.copyWith(
      transactions: [...current.transactions, ...imported],
      categories: categories,
    );
  }

  static List<List<String>> _parseCsv(String input) {
    final source = input.startsWith('\uFEFF') ? input.substring(1) : input;
    final rows = <List<String>>[];
    final row = <String>[];
    final field = StringBuffer();
    var quoted = false;

    for (var index = 0; index < source.length; index++) {
      final character = source[index];
      if (quoted) {
        if (character == '"') {
          if (index + 1 < source.length && source[index + 1] == '"') {
            field.write('"');
            index++;
          } else {
            quoted = false;
          }
        } else {
          field.write(character);
        }
        continue;
      }

      if (character == '"' && field.length == 0) {
        quoted = true;
      } else if (character == ',' || character == '\n' || character == '\r') {
        row.add(field.toString());
        field.clear();
        if (character == ',') continue;
        if (character == '\r' &&
            index + 1 < source.length &&
            source[index + 1] == '\n') {
          index++;
        }
        rows.add(List.unmodifiable(row));
        row.clear();
      } else if (character == '"') {
        throw const CsvImportException('The CSV contains an unexpected quote.');
      } else {
        field.write(character);
      }
    }

    if (quoted) {
      throw const CsvImportException(
          'The CSV contains an unclosed quoted field.');
    }
    if (field.length > 0 || row.isNotEmpty) {
      row.add(field.toString());
      rows.add(List.unmodifiable(row));
    }
    return rows;
  }

  static int _headerIndex(List<String> headers, Set<String> aliases) =>
      headers.indexWhere(aliases.contains);

  static String _normalizeHeader(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static double _parseAmount(String value) {
    var normalized = value.replaceAll(',', '').replaceAll(
          RegExp(r'[^\d.+\-()]'),
          '',
        );
    if (normalized.startsWith('(') && normalized.endsWith(')')) {
      normalized = '-${normalized.substring(1, normalized.length - 1)}';
    }
    final amount = double.tryParse(normalized);
    if (amount == null || !amount.isFinite || amount == 0) {
      throw const FormatException('Amount must be a non-zero number.');
    }
    return amount;
  }

  static TransactionKind _parseKind(String value, double amount) {
    switch (value.toLowerCase()) {
      case 'expense':
      case 'debit':
      case 'outflow':
        return TransactionKind.expense;
      case 'income':
      case 'credit':
      case 'inflow':
        return TransactionKind.income;
      case '':
        if (amount < 0) return TransactionKind.expense;
        throw const FormatException(
          'Transaction type is missing; use Income or Expense.',
        );
      default:
        throw FormatException(
          'Unknown transaction type "$value"; use Income or Expense.',
        );
    }
  }

  static DateTime _parseOccurredAt(String dateText, String timeText) {
    final parsed = _parseDate(dateText);
    if (timeText.isEmpty) return parsed;
    final time = _parseTime(timeText);
    return DateTime(
      parsed.year,
      parsed.month,
      parsed.day,
      time.hour,
      time.minute,
      time.second,
    );
  }

  static DateTime _parseDate(String value) {
    final isoDate = DateTime.tryParse(value);
    if (isoDate != null) return isoDate;

    final match =
        RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})$').firstMatch(value);
    if (match != null) {
      final day = int.parse(match.group(1)!);
      final month = int.parse(match.group(2)!);
      final year = int.parse(match.group(3)!);
      final date = DateTime(year, month, day);
      if (date.year == year && date.month == month && date.day == day) {
        return date;
      }
    }
    throw FormatException(
      'Unrecognized date "$value"; use YYYY-MM-DD or DD/MM/YYYY.',
    );
  }

  static DateTime _parseTime(String value) {
    final match = RegExp(
      r'^(\d{1,2}):(\d{2})(?::(\d{2}))?\s*([AaPp][Mm])?$',
    ).firstMatch(value);
    if (match != null) {
      var hour = int.parse(match.group(1)!);
      final minute = int.parse(match.group(2)!);
      final second = int.tryParse(match.group(3) ?? '0')!;
      final period = match.group(4)?.toLowerCase();
      if (minute <= 59 &&
          second <= 59 &&
          ((period == null && hour <= 23) ||
              (period != null && hour >= 1 && hour <= 12))) {
        if (period == 'pm' && hour < 12) hour += 12;
        if (period == 'am' && hour == 12) hour = 0;
        return DateTime(2000, 1, 1, hour, minute, second);
      }
    }
    throw FormatException('Unrecognized time "$value"; use HH:MM or h:mm AM.');
  }

  static FinanceCategory _findOrCreateCategory(
    List<FinanceCategory> categories,
    TransactionKind kind,
    String name,
    String subcategory,
  ) {
    final categoryIndex = categories.indexWhere(
      (category) =>
          category.kind == kind &&
          category.name.toLowerCase() == name.toLowerCase(),
    );
    if (categoryIndex < 0) {
      final created = FinanceCategory(
        id: const Uuid().v4(),
        name: name,
        kind: kind,
        subcategories: [subcategory],
        iconKey: defaultIconForCategory(name),
        isCustom: true,
      );
      categories.add(created);
      return created;
    }

    var category = categories[categoryIndex];
    if (!category.subcategories.any(
      (item) => item.toLowerCase() == subcategory.toLowerCase(),
    )) {
      category = category.withSubcategory(subcategory);
      categories[categoryIndex] = category;
    }
    return category;
  }
}
