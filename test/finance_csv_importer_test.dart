import 'package:finance_tracker/models/finance_data.dart';
import 'package:finance_tracker/services/finance_csv_importer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('imports quoted fields, dates, types, and new categories', () {
    const csv =
        '\uFEFFDate,Type,Amount,Category,Subcategory,Description,Time\r\n'
        '2025-03-16,Expense,"1,250.50",Food & dining,Groceries,"Market, ""fresh""",10:30 AM\r\n'
        '17/03/2025,Income,2400,Consulting,Contract,March invoice,14:15';

    final imported = FinanceCsvImporter.importTransactions(
      csv,
      FinanceData.initial(),
    );

    expect(imported.transactions, hasLength(2));
    expect(imported.transactions.first.amount, 1250.5);
    expect(imported.transactions.first.kind, TransactionKind.expense);
    expect(
      imported.transactions.first.description,
      'Market, "fresh"',
    );
    expect(
      imported.transactions.first.occurredAt,
      DateTime(2025, 3, 16, 10, 30),
    );
    expect(imported.transactions.last.kind, TransactionKind.income);
    expect(
      imported.transactions.last.occurredAt,
      DateTime(2025, 3, 17, 14, 15),
    );
    expect(imported.categories.last.name, 'Consulting');
    expect(imported.categories.last.isCustom, isTrue);
  });

  test('rejects invalid rows without modifying the existing ledger', () {
    const csv = 'Date,Type,Amount,Category,Subcategory\n'
        '2025-03-16,Expense,not-a-number,Food,Groceries';
    final existing = FinanceData.initial();

    expect(
      () => FinanceCsvImporter.importTransactions(csv, existing),
      throwsA(isA<CsvImportException>()),
    );
    expect(existing.transactions, isEmpty);
    expect(
        existing.categories, hasLength(FinanceData.defaultCategories().length));
  });

  test('reports unclosed quoted fields', () {
    expect(
      () => FinanceCsvImporter.importTransactions(
        'Date,Type,Amount,Category,Subcategory,Description\n'
        '2025-03-16,Expense,20,Food,Groceries,"unclosed',
        FinanceData.initial(),
      ),
      throwsA(isA<CsvImportException>()),
    );
  });
}
