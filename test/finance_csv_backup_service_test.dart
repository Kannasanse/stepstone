import 'package:finance_tracker/models/finance_data.dart';
import 'package:finance_tracker/services/finance_csv_backup_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('CSV backup round-trips account records and draft state', () {
    final loan = FinanceLoan(
      id: 'loan-1',
      principal: 100000,
      annualInterestRate: 12,
      tenureMonths: 24,
      startDate: DateTime(2025, 1, 10),
      firstEmiDate: DateTime(2025, 2, 10),
    );
    final original = FinanceData(
      transactions: [
        FinanceTransaction.create(
          id: 'tx-1',
          kind: TransactionKind.expense,
          amount: loan.emiAmount,
          categoryId: 'expense_loans',
          subcategory: 'EMI',
          description: 'EMI, February',
          occurredAt: DateTime(2025, 2, 10),
          attachments: const [
            AttachmentRef(
              path: '/local/receipt.jpg',
              name: 'receipt.jpg',
              isImage: true,
            ),
          ],
          isDraft: true,
          loanId: loan.id,
          loanInstallmentIndex: 0,
        ),
      ],
      categories: FinanceData.defaultCategories(),
      loans: [loan],
      themeMode: AppThemeMode.dark,
    );

    final result = FinanceCsvBackupService.importBackup(
      FinanceCsvBackupService.export(original),
      FinanceData.initial(),
    );

    expect(result.data.transactions.single.description, 'EMI, February');
    expect(result.data.transactions.single.isDraft, isTrue);
    expect(result.data.transactions.single.attachments, isEmpty);
    expect(result.data.categories.map((item) => item.id),
        original.categories.map((item) => item.id));
    expect(result.data.loans.single.emiAmount, loan.emiAmount);
    expect(result.data.themeMode, AppThemeMode.dark);
    expect(result.addedTransactions, 1);
    expect(result.addedLoans, 1);
  });

  test('merges by stable ID and preserves local-only transactions', () {
    final exported = FinanceData(
      transactions: [_transaction('shared', 20), _transaction('remote', 30)],
      categories: FinanceData.defaultCategories(),
    );
    final local = FinanceData(
      transactions: [_transaction('shared', 10), _transaction('local', 5)],
      categories: FinanceData.defaultCategories(),
    );

    final result = FinanceCsvBackupService.importBackup(
      FinanceCsvBackupService.export(exported),
      local,
    );
    final repeated = FinanceCsvBackupService.importBackup(
      FinanceCsvBackupService.export(exported),
      result.data,
    );

    expect(result.data.transactions, hasLength(3));
    expect(
      result.data.transactions
          .singleWhere((item) => item.id == 'shared')
          .amount,
      20,
    );
    expect(result.updatedTransactions, 1);
    expect(result.addedTransactions, 1);
    expect(repeated.data.transactions, hasLength(3));
    expect(repeated.addedTransactions, 0);
  });

  test('merge keeps existing local attachment references', () {
    final exported = FinanceData(
      transactions: [_transaction('shared', 20)],
      categories: FinanceData.defaultCategories(),
    );
    final local = FinanceData(
      transactions: [
        FinanceTransaction(
          id: 'shared',
          kind: TransactionKind.expense,
          amount: 10,
          categoryId: 'expense_food',
          subcategory: 'Groceries',
          description: 'shared',
          occurredAt: DateTime(2025, 3, 16),
          attachments: const [
            AttachmentRef(
              path: '/local/receipt.jpg',
              name: 'receipt.jpg',
              isImage: true,
            ),
          ],
        ),
      ],
      categories: FinanceData.defaultCategories(),
    );

    final result = FinanceCsvBackupService.importBackup(
      FinanceCsvBackupService.export(exported),
      local,
    );

    expect(result.data.transactions.single.amount, 20);
    expect(
      result.data.transactions.single.attachments.single.path,
      '/local/receipt.jpg',
    );
  });

  test('rejects transaction-import CSV as an account backup', () {
    expect(
      () => FinanceCsvBackupService.importBackup(
        'Date,Type,Amount,Category,Subcategory\n'
        '2025-03-16,Expense,20,Food,Groceries',
        FinanceData.initial(),
      ),
      throwsA(isA<CsvBackupException>()),
    );
  });
}

FinanceTransaction _transaction(String id, double amount) => FinanceTransaction(
      id: id,
      kind: TransactionKind.expense,
      amount: amount,
      categoryId: 'expense_food',
      subcategory: 'Groceries',
      description: id,
      occurredAt: DateTime(2025, 3, 16),
      attachments: const [],
    );
