// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/finance_data.dart';
import '../services/loan_amortization.dart';

class LoanSummaryScreen extends StatelessWidget {
  const LoanSummaryScreen({
    required this.loan,
    required this.transactions,
    super.key,
  });

  final FinanceLoan loan;
  final List<FinanceTransaction> transactions;

  @override
  Widget build(BuildContext context) {
    final now = DateUtils.dateOnly(DateTime.now());
    final schedule = LoanAmortization.calculate(
      loan,
      transactions: transactions,
      asOfDate: now,
    );
    final paidInstallments = {
      for (final transaction in transactions)
        if (transaction.loanId == loan.id &&
            !transaction.isDraft &&
            !transaction.occurredAt.isAfter(now) &&
            transaction.loanInstallmentIndex != null)
          transaction.loanInstallmentIndex!,
    };
    final draftInstallments = {
      for (final transaction in transactions)
        if (transaction.loanId == loan.id &&
            transaction.isDraft &&
            transaction.loanInstallmentIndex != null)
          transaction.loanInstallmentIndex!,
    };
    final currentBalance = schedule.balanceAt(now);
    final nextEmi = schedule.installments
        .where((entry) => !entry.dueDate.isBefore(now))
        .firstOrNull;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Loan summary'),
        actions: [
          IconButton(
            tooltip: 'Edit loan',
            onPressed: () => Navigator.of(context).pop(true),
            icon: const Icon(Icons.edit_outlined),
          ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                Text(
                  loan.name,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                if (loan.description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(loan.description),
                ],
                const SizedBox(height: 16),
                _BalanceCard(
                  balance: currentBalance,
                  nextEmi: nextEmi?.payment,
                ),
                const SizedBox(height: 12),
                _LoanDetailsCard(
                    loan: loan, totalInterest: schedule.totalInterest),
                const SizedBox(height: 20),
                Text(
                  'Preclosures',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 8),
                if (loan.preclosures.isEmpty)
                  const Text('No preclosures recorded.')
                else
                  for (final preclosure in loan.preclosures)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.payments_outlined),
                      title: Text(_currency(preclosure.amount)),
                      subtitle: Text(
                        '${_date(preclosure.date)} · '
                        '${_adjustmentName(preclosure.adjustment)}',
                      ),
                    ),
                const SizedBox(height: 16),
                Text(
                  'Amortization schedule',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 4),
                const Text('Principal and interest split for each EMI.'),
                const SizedBox(height: 8),
              ]),
            ),
          ),
          if (schedule.installments.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: Text('This loan is fully paid off.')),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final installment = schedule.installments[index];
                    final isPaid =
                        paidInstallments.contains(installment.installmentIndex);
                    final isDraft = draftInstallments
                        .contains(installment.installmentIndex);
                    final status = isPaid
                        ? 'Paid'
                        : isDraft
                            ? 'Draft'
                            : installment.dueDate.isBefore(now)
                                ? 'Awaiting confirmation'
                                : 'Upcoming';
                    return Card(
                      child: ListTile(
                        title: Text(
                          'EMI ${installment.installmentIndex + 1} · '
                          '${_date(installment.dueDate)}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Text(
                            'Principal ${_currency(installment.principal)} · '
                            'Interest ${_currency(installment.interest)}\n'
                            'Payment ${_currency(installment.payment)} · '
                            'Balance ${_currency(installment.balance)}',
                          ),
                        ),
                        trailing: Text(
                          status,
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            color: isPaid
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        isThreeLine: true,
                      ),
                    );
                  },
                  childCount: schedule.installments.length,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.balance, required this.nextEmi});

  final double balance;
  final double? nextEmi;

  @override
  Widget build(BuildContext context) => Card(
        color: Theme.of(context).colorScheme.primaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Outstanding principal'),
              const SizedBox(height: 4),
              Text(
                _currency(balance),
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              if (nextEmi != null) ...[
                const SizedBox(height: 12),
                Text('Next EMI · ${_currency(nextEmi!)}'),
              ],
            ],
          ),
        ),
      );
}

class _LoanDetailsCard extends StatelessWidget {
  const _LoanDetailsCard({required this.loan, required this.totalInterest});

  final FinanceLoan loan;
  final double totalInterest;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _detail('Original principal', _currency(loan.principal)),
              _detail('Interest rate', '${loan.annualInterestRate}% p.a.'),
              _detail('Original tenure', '${loan.tenureMonths} months'),
              _detail('Loan start', _date(loan.startDate)),
              _detail('First EMI due', _date(loan.firstEmiDate)),
              _detail('Projected total interest', _currency(totalInterest)),
            ],
          ),
        ),
      );
}

Widget _detail(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );

String _adjustmentName(PreclosureAdjustment adjustment) => switch (adjustment) {
      PreclosureAdjustment.reduceTenure => 'Reduce Tenure',
      PreclosureAdjustment.reduceEmi => 'Reduce EMI',
    };

String _date(DateTime date) => DateFormat('d MMM yyyy').format(date);

String _currency(double amount) => NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: 2,
    ).format(amount);
