import 'dart:math' as math;

import '../models/finance_data.dart';

class LoanAmortizationEntry {
  const LoanAmortizationEntry({
    required this.installmentIndex,
    required this.dueDate,
    required this.payment,
    required this.principal,
    required this.interest,
    required this.balance,
  });

  final int installmentIndex;
  final DateTime dueDate;
  final double payment;
  final double principal;
  final double interest;
  final double balance;
}

class LoanAmortizationResult {
  const LoanAmortizationResult._(
    this.installments,
    this.initialBalance,
    this.totalInterest,
    this._balanceEvents,
  );

  final List<LoanAmortizationEntry> installments;
  final double initialBalance;
  final double totalInterest;
  final List<_LoanBalanceEvent> _balanceEvents;

  double balanceAt(DateTime date) {
    var balance = initialBalance;
    for (final event in _balanceEvents) {
      if (event.date.isAfter(date)) break;
      balance = event.balance;
    }
    return balance;
  }
}

class _LoanBalanceEvent {
  const _LoanBalanceEvent(this.date, this.balance);

  final DateTime date;
  final double balance;
}

class LoanPreclosureImpact {
  const LoanPreclosureImpact({
    required this.monthsReduced,
    required this.emiReduction,
    required this.interestSavings,
    required this.updatedBalance,
  });

  final int monthsReduced;
  final double emiReduction;
  final double interestSavings;
  final double updatedBalance;
}

class LoanAmortization {
  const LoanAmortization._();

  static LoanAmortizationResult calculate(
    FinanceLoan loan, {
    Iterable<FinanceTransaction> transactions = const [],
    DateTime? asOfDate,
  }) {
    final asOf = asOfDate ?? DateTime.now();
    final monthlyRate = loan.annualInterestRate / 1200;
    final confirmedPayments = {
      for (final transaction in transactions)
        if (transaction.loanId == loan.id &&
            !transaction.isDraft &&
            transaction.loanInstallmentIndex != null &&
            transaction.amount > 0 &&
            !transaction.occurredAt.isAfter(asOf))
          transaction.loanInstallmentIndex!: transaction.amount,
    };
    final orderedPreclosures = loan.preclosures.asMap().entries.toList()
      ..sort((a, b) {
        final dateOrder = a.value.date.compareTo(b.value.date);
        return dateOrder == 0 ? a.key.compareTo(b.key) : dateOrder;
      });
    final balanceEvents = <_LoanBalanceEvent>[];
    final installments = <LoanAmortizationEntry>[];
    var preclosureIndex = 0;
    var balance = _money(loan.principal);
    var scheduledPaymentsRemaining = loan.tenureMonths;
    var emi = loan.emiAmount;
    var totalInterest = 0.0;

    void applyPreclosure(LoanPreclosure preclosure) {
      if (preclosure.date.isBefore(loan.startDate)) {
        throw const FormatException(
          'A preclosure date cannot be before the loan start date.',
        );
      }
      if (!preclosure.amount.isFinite || preclosure.amount <= 0) {
        throw const FormatException(
          'Preclosure amount must be greater than 0.',
        );
      }
      if (preclosure.amount > balance + 0.005) {
        throw const FormatException(
          'Preclosure amount exceeds the outstanding principal on that date.',
        );
      }
      balance = _money(math.max(0, balance - preclosure.amount));
      balanceEvents.add(_LoanBalanceEvent(preclosure.date, balance));
      if (balance == 0) return;

      switch (preclosure.adjustment) {
        case PreclosureAdjustment.reduceTenure:
          scheduledPaymentsRemaining = _monthsToPayoff(
            balance,
            monthlyRate,
            emi,
          );
          break;
        case PreclosureAdjustment.reduceEmi:
          if (scheduledPaymentsRemaining < 1) {
            throw const FormatException(
              'No remaining installments are available to reduce the EMI.',
            );
          }
          emi = _calculateEmi(
            balance,
            monthlyRate,
            scheduledPaymentsRemaining,
          );
          break;
      }
    }

    for (var index = 0;
        index < 1200 && balance > 0 && scheduledPaymentsRemaining > 0;
        index++) {
      final dueDate = loan.emiDateForInstallment(index);
      while (preclosureIndex < orderedPreclosures.length &&
          orderedPreclosures[preclosureIndex].value.date.isBefore(dueDate)) {
        applyPreclosure(orderedPreclosures[preclosureIndex++].value);
        if (balance == 0) break;
      }
      if (balance == 0) break;

      final interest = _money(balance * monthlyRate);
      final dueAmount = _money(balance + interest);
      final scheduledPayment = scheduledPaymentsRemaining <= 1
          ? dueAmount
          : math.min(emi, dueAmount).toDouble();
      final isPastDue = !dueDate.isAfter(asOf);
      final payment = isPastDue ? confirmedPayments[index] : scheduledPayment;
      final scheduledPrincipal =
          _money(math.min(balance, scheduledPayment - interest));
      final principal = payment == null
          ? 0.0
          : _money(math.min(balance, math.max(0, payment - interest)));
      if (scheduledPrincipal <= 0) {
        throw const FormatException(
          'The EMI does not reduce the outstanding loan balance.',
        );
      }
      balance = _money(math.max(0, balance - principal));
      totalInterest = _money(totalInterest + interest);
      installments.add(
        LoanAmortizationEntry(
          installmentIndex: index,
          dueDate: dueDate,
          payment: _money(payment ?? scheduledPayment),
          principal: payment == null ? scheduledPrincipal : principal,
          interest: interest,
          balance: balance,
        ),
      );
      balanceEvents.add(_LoanBalanceEvent(dueDate, balance));
      if (payment != null) scheduledPaymentsRemaining--;
      if (payment != null && scheduledPaymentsRemaining == 0 && balance > 0) {
        scheduledPaymentsRemaining = _monthsToPayoff(balance, monthlyRate, emi);
      }

      while (preclosureIndex < orderedPreclosures.length &&
          orderedPreclosures[preclosureIndex].value.date == dueDate) {
        applyPreclosure(orderedPreclosures[preclosureIndex++].value);
        if (balance == 0) break;
      }
    }

    if (balance > 0) {
      throw const FormatException(
        'The loan cannot be repaid within its scheduled tenure.',
      );
    }
    if (preclosureIndex < orderedPreclosures.length) {
      throw const FormatException(
        'A preclosure date falls after the loan has been paid off.',
      );
    }

    return LoanAmortizationResult._(
      List.unmodifiable(installments),
      loan.principal,
      totalInterest,
      List.unmodifiable(balanceEvents),
    );
  }

  static LoanPreclosureImpact previewPreclosure(
    FinanceLoan loan,
    LoanPreclosure preclosure, {
    Iterable<FinanceTransaction> transactions = const [],
    DateTime? asOfDate,
  }) {
    final transactionList = transactions.toList(growable: false);
    if (transactionList.any(
      (transaction) =>
          transaction.loanId == loan.id &&
          transaction.isDraft &&
          transaction.occurredAt.isBefore(preclosure.date.add(
            const Duration(days: 1),
          )),
    )) {
      throw const FormatException(
        'Confirm or remove EMI drafts due on or before the preclosure date first.',
      );
    }
    final before = calculate(
      loan,
      transactions: transactionList,
      asOfDate: asOfDate,
    );
    final outstanding = before.balanceAt(preclosure.date);
    if (preclosure.date.isBefore(loan.startDate)) {
      throw const FormatException(
        'A preclosure date cannot be before the loan start date.',
      );
    }
    if (preclosure.amount > outstanding + 0.005) {
      throw const FormatException(
        'Preclosure amount exceeds the outstanding principal on that date.',
      );
    }
    final after = calculate(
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
      ),
      transactions: transactionList,
      asOfDate: asOfDate,
    );
    final nextBefore = _nextInstallment(before, preclosure.date);
    final nextAfter = _nextInstallment(after, preclosure.date);

    return LoanPreclosureImpact(
      monthsReduced: math.max(
        0,
        before.installments.length - after.installments.length,
      ),
      emiReduction: _money(
        math.max(0, (nextBefore?.payment ?? 0) - (nextAfter?.payment ?? 0)),
      ),
      interestSavings:
          _money(math.max(0, before.totalInterest - after.totalInterest)),
      updatedBalance: after.balanceAt(preclosure.date),
    );
  }

  static LoanAmortizationEntry? _nextInstallment(
    LoanAmortizationResult result,
    DateTime date,
  ) {
    for (final installment in result.installments) {
      if (installment.dueDate.isAfter(date)) return installment;
    }
    return null;
  }

  static int _monthsToPayoff(
    double principal,
    double monthlyRate,
    double payment,
  ) {
    var balance = principal;
    var count = 0;
    while (balance > 0 && count < 600) {
      final interest = _money(balance * monthlyRate);
      final actualPayment = math.min(payment, _money(balance + interest));
      final principalPaid = _money(actualPayment - interest);
      if (principalPaid <= 0) {
        throw const FormatException(
          'The EMI does not reduce the outstanding loan balance.',
        );
      }
      balance = _money(math.max(0, balance - principalPaid));
      count++;
    }
    if (balance > 0) {
      throw const FormatException(
        'The loan cannot be repaid within 600 installments.',
      );
    }
    return count;
  }

  static double _calculateEmi(
    double principal,
    double monthlyRate,
    int installments,
  ) {
    final value = monthlyRate == 0
        ? principal / installments
        : principal *
            monthlyRate /
            (1 - math.pow(1 + monthlyRate, -installments));
    final emi = _money(value);
    if (emi <= 0) {
      throw const FormatException('The calculated EMI must be greater than 0.');
    }
    return emi;
  }

  static double _money(num value) => (value * 100).roundToDouble() / 100;
}
