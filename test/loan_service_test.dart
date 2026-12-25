import 'package:finance_tracker/models/finance_data.dart';
import 'package:finance_tracker/services/loan_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('calculates reducing-balance and zero-interest EMI amounts', () {
    final interestLoan = _loan(
      principal: 100000,
      annualInterestRate: 12,
      tenureMonths: 12,
    );
    final zeroInterestLoan = _loan(
      principal: 12000,
      annualInterestRate: 0,
      tenureMonths: 12,
    );

    expect(interestLoan.emiAmount, 8884.88);
    expect(zeroInterestLoan.emiAmount, 1000);
  });

  test('clamps monthly due dates to the last day of shorter months', () {
    final loan = _loan(firstEmiDate: DateTime(2026, 1, 31));

    expect(loan.emiDateForInstallment(0), DateTime(2026, 1, 31));
    expect(loan.emiDateForInstallment(1), DateTime(2026, 2, 28));
    expect(loan.emiDateForInstallment(2), DateTime(2026, 3, 31));
  });

  test('creates one draft for each due month and never duplicates them', () {
    final loan = _loan(
      firstEmiDate: DateTime(2026, 1, 31),
      tenureMonths: 5,
    );
    final initial = FinanceData(
      transactions: const [],
      categories: FinanceData.defaultCategories(),
      loans: [loan],
    );

    final generated = LoanService.generateDueDrafts(
      initial,
      DateTime(2026, 3, 2),
    );
    final drafts = generated.transactions;

    expect(drafts, hasLength(3));
    expect(drafts.every((transaction) => transaction.isDraft), isTrue);
    expect(drafts.every((transaction) => transaction.description == 'Loan EMI'),
        isTrue);
    expect(
      drafts.map((transaction) => transaction.occurredAt),
      [DateTime(2026, 1, 31), DateTime(2026, 2, 28), DateTime(2026, 3, 31)],
    );
    expect(drafts.every((transaction) => transaction.amount == loan.emiAmount),
        isTrue);
    expect(
      identical(
        LoanService.generateDueDrafts(generated, DateTime(2026, 3, 2)),
        generated,
      ),
      isTrue,
    );
  });

  test('does not replace an approved EMI with a new draft', () {
    final loan = _loan(firstEmiDate: DateTime(2026, 1, 1));
    final draft = FinanceTransaction.create(
      kind: TransactionKind.expense,
      amount: loan.emiAmount,
      categoryId: 'expense_loans',
      subcategory: 'EMI',
      description: 'Loan EMI',
      occurredAt: DateTime(2026, 1, 1),
      attachments: const [],
      loanId: loan.id,
      loanInstallmentIndex: 0,
      isDraft: false,
    );
    final data = FinanceData(
      transactions: [draft],
      categories: FinanceData.defaultCategories(),
      loans: [loan],
    );

    final restored = LoanService.generateDueDrafts(data, DateTime(2026, 1, 1));

    expect(restored.transactions, hasLength(1));
    expect(restored.transactions.single.isDraft, isFalse);
  });
}

FinanceLoan _loan({
  double principal = 12000,
  double annualInterestRate = 0,
  int tenureMonths = 12,
  DateTime? firstEmiDate,
}) =>
    FinanceLoan(
      id: 'loan-1',
      principal: principal,
      annualInterestRate: annualInterestRate,
      tenureMonths: tenureMonths,
      startDate: DateTime(2025, 1, 1),
      firstEmiDate: firstEmiDate ?? DateTime(2026, 1, 1),
    );
