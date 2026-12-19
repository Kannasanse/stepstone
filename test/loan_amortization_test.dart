import 'package:finance_tracker/models/finance_data.dart';
import 'package:finance_tracker/services/loan_amortization.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reduce tenure keeps the EMI and shortens the schedule', () {
    final loan = _loan();
    final preclosure = _preclosure(
      id: 'reduce-tenure',
      amount: 3000,
      date: DateTime(2026, 1, 15),
      adjustment: PreclosureAdjustment.reduceTenure,
    );

    final impact = LoanAmortization.previewPreclosure(
      loan,
      preclosure,
      asOfDate: DateTime(2026, 1, 1),
    );
    final updated = LoanAmortization.calculate(
      _withPreclosure(loan, preclosure),
      asOfDate: DateTime(2026, 1, 1),
    );

    expect(impact.monthsReduced, 3);
    expect(impact.emiReduction, 0);
    expect(impact.updatedBalance, 9000);
    expect(updated.installments, hasLength(9));
    expect(updated.installments.first.payment, 1000);
  });

  test('reduce EMI preserves the end date and recalculates the payment', () {
    final loan = _loan();
    final preclosure = _preclosure(
      id: 'reduce-emi',
      amount: 3000,
      date: DateTime(2026, 1, 15),
      adjustment: PreclosureAdjustment.reduceEmi,
    );

    final impact = LoanAmortization.previewPreclosure(
      loan,
      preclosure,
      asOfDate: DateTime(2026, 1, 1),
    );
    final updated = LoanAmortization.calculate(
      _withPreclosure(loan, preclosure),
      asOfDate: DateTime(2026, 1, 1),
    );

    expect(impact.monthsReduced, 0);
    expect(impact.emiReduction, 250);
    expect(updated.installments, hasLength(12));
    expect(updated.installments[0].payment, 750);
    expect(updated.installments.last.dueDate, DateTime(2027, 1, 1));
  });

  test('same-day preclosure is applied after that date EMI', () {
    final loan = _loan();
    final preclosure = _preclosure(
      id: 'same-day',
      amount: 3000,
      date: DateTime(2026, 3, 1),
      adjustment: PreclosureAdjustment.reduceEmi,
    );

    final updated = LoanAmortization.calculate(
      _withPreclosure(loan, preclosure),
      asOfDate: DateTime(2026, 1, 1),
    );
    final impact = LoanAmortization.previewPreclosure(
      loan,
      preclosure,
      asOfDate: DateTime(2026, 1, 1),
    );

    expect(updated.installments[1].payment, 1000);
    expect(updated.balanceAt(DateTime(2026, 3, 1)), 7000);
    expect(updated.installments[2].payment, 700);
    expect(impact.emiReduction, 300);
  });

  test('preclosure preview reports future interest savings', () {
    final loan = _loan(interestRate: 12);
    final preclosure = _preclosure(
      id: 'interest-savings',
      amount: 3000,
      date: DateTime(2026, 1, 15),
      adjustment: PreclosureAdjustment.reduceTenure,
    );

    final impact = LoanAmortization.previewPreclosure(
      loan,
      preclosure,
      asOfDate: DateTime(2026, 1, 1),
    );

    expect(impact.interestSavings, greaterThan(0));
  });

  test('preclosure cannot exceed the outstanding balance', () {
    final loan = _loan();
    final preclosure = _preclosure(
      id: 'overpayment',
      amount: 12001,
      date: DateTime(2026, 1, 15),
      adjustment: PreclosureAdjustment.reduceTenure,
    );

    expect(
      () => LoanAmortization.previewPreclosure(loan, preclosure),
      throwsFormatException,
    );
  });

  test('only a confirmed EMI reduces outstanding principal', () {
    final loan = _loan();
    final dueDate = DateTime(2026, 2, 1);
    final draft = FinanceTransaction.create(
      kind: TransactionKind.expense,
      amount: 1000,
      categoryId: 'expense_loans',
      subcategory: 'EMI',
      description: 'Test loan EMI',
      occurredAt: dueDate,
      attachments: const [],
      isDraft: true,
      loanId: loan.id,
      loanInstallmentIndex: 0,
    );
    final saved = draft.withDraftStatus(false);
    final asOfDate = DateTime(2026, 2, 2);

    final unpaid = LoanAmortization.calculate(
      loan,
      transactions: [draft],
      asOfDate: asOfDate,
    );
    final paid = LoanAmortization.calculate(
      loan,
      transactions: [saved],
      asOfDate: asOfDate,
    );

    expect(unpaid.balanceAt(asOfDate), 12000);
    expect(paid.balanceAt(asOfDate), 11000);
  });

  test('preclosure preview requires earlier EMI drafts to be resolved', () {
    final loan = _loan();
    final draft = FinanceTransaction.create(
      kind: TransactionKind.expense,
      amount: 1000,
      categoryId: 'expense_loans',
      subcategory: 'EMI',
      description: 'Test loan EMI',
      occurredAt: DateTime(2026, 2, 1),
      attachments: const [],
      isDraft: true,
      loanId: loan.id,
      loanInstallmentIndex: 0,
    );
    final preclosure = _preclosure(
      id: 'after-unconfirmed-emi',
      amount: 3000,
      date: DateTime(2026, 2, 15),
      adjustment: PreclosureAdjustment.reduceTenure,
    );

    expect(
      () => LoanAmortization.previewPreclosure(
        loan,
        preclosure,
        transactions: [draft],
        asOfDate: DateTime(2026, 2, 2),
      ),
      throwsFormatException,
    );
  });
}

FinanceLoan _loan({double interestRate = 0}) => FinanceLoan(
      id: 'loan-1',
      name: 'Test loan',
      principal: 12000,
      annualInterestRate: interestRate,
      tenureMonths: 12,
      startDate: DateTime(2026, 1, 1),
      firstEmiDate: DateTime(2026, 2, 1),
    );

LoanPreclosure _preclosure({
  required String id,
  required double amount,
  required DateTime date,
  required PreclosureAdjustment adjustment,
}) =>
    LoanPreclosure(
      id: id,
      amount: amount,
      date: date,
      adjustment: adjustment,
    );

FinanceLoan _withPreclosure(FinanceLoan loan, LoanPreclosure preclosure) =>
    FinanceLoan(
      id: loan.id,
      name: loan.name,
      description: loan.description,
      principal: loan.principal,
      annualInterestRate: loan.annualInterestRate,
      tenureMonths: loan.tenureMonths,
      startDate: loan.startDate,
      firstEmiDate: loan.firstEmiDate,
      preclosures: [...loan.preclosures, preclosure],
    );
