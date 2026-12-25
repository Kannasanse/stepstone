// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/finance_data.dart';
import 'loan_form_screen.dart';
import 'loan_summary_screen.dart';

typedef LoanChangeHandler = Future<bool> Function(List<FinanceLoan> loans);

class LoanManagerScreen extends StatefulWidget {
  const LoanManagerScreen({
    required this.initialLoans,
    required this.transactions,
    required this.onChanged,
    this.maskAmounts = false,
    super.key,
  });

  final List<FinanceLoan> initialLoans;
  final List<FinanceTransaction> transactions;
  final LoanChangeHandler onChanged;
  final bool maskAmounts;

  @override
  State<LoanManagerScreen> createState() => _LoanManagerScreenState();
}

class _LoanManagerScreenState extends State<LoanManagerScreen> {
  late List<FinanceLoan> _loans = [...widget.initialLoans];
  bool _busy = false;

  Future<void> _addLoan() async {
    if (_busy) return;
    final loan = await Navigator.of(context).push<FinanceLoan>(
      MaterialPageRoute(
        builder: (_) => LoanFormScreen(maskAmounts: widget.maskAmounts),
      ),
    );
    if (loan == null || !mounted) return;
    await _saveLoans([..._loans, loan]);
  }

  Future<void> _editLoan(FinanceLoan current) async {
    if (_busy) return;
    final edited = await Navigator.of(context).push<FinanceLoan>(
      MaterialPageRoute(
        builder: (_) => LoanFormScreen(
          existing: current,
          transactions: widget.transactions,
          maskAmounts: widget.maskAmounts,
        ),
      ),
    );
    if (edited == null || !mounted) return;
    await _saveLoans([
      for (final loan in _loans) loan.id == edited.id ? edited : loan,
    ]);
  }

  Future<void> _openSummary(FinanceLoan loan) async {
    final editRequested = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => LoanSummaryScreen(
          loan: loan,
          transactions: widget.transactions,
          maskAmounts: widget.maskAmounts,
        ),
      ),
    );
    if (editRequested == true && mounted) await _editLoan(loan);
  }

  Future<void> _deleteLoan(FinanceLoan loan) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove loan?'),
        content: const Text(
          'Pending EMI drafts for this loan will be removed. Saved transactions will remain in your history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _saveLoans(_loans.where((item) => item.id != loan.id).toList());
  }

  Future<void> _saveLoans(List<FinanceLoan> loans) async {
    setState(() => _busy = true);
    try {
      if (await widget.onChanged(loans) && mounted) {
        setState(() => _loans = loans);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalPrincipal =
        _loans.fold<double>(0, (total, loan) => total + loan.principal);
    final totalEmi =
        _loans.fold<double>(0, (total, loan) => total + loan.emiAmount);
    return Scaffold(
      appBar: AppBar(title: const Text('Loans')),
      body: _loans.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.account_balance_outlined,
                      size: 52,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'No loans added yet',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Add a loan to calculate its EMI and prepare monthly drafts for review.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
              itemCount: _loans.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final loan = _loans[index];
                final principalLabel = widget.maskAmounts
                    ? _percentageShare(loan.principal, totalPrincipal)
                    : _formatCurrency(loan.principal);
                final emiLabel = widget.maskAmounts
                    ? _percentageShare(loan.emiAmount, totalEmi)
                    : _formatCurrency(loan.emiAmount);
                return Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                    leading: CircleAvatar(
                      backgroundColor:
                          Theme.of(context).colorScheme.tertiaryContainer,
                      child: Icon(
                        Icons.account_balance_wallet_outlined,
                        color:
                            Theme.of(context).colorScheme.onTertiaryContainer,
                      ),
                    ),
                    title: Text(
                      '${loan.name} · $principalLabel',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '${loan.description.isNotEmpty ? '${loan.description}\n' : ''}'
                        '$emiLabel ${widget.maskAmounts ? 'of total EMI' : 'monthly'} · '
                        '${loan.annualInterestRate}% p.a. · '
                        '${loan.tenureMonths} months\n'
                        'Starts ${_date(loan.startDate)} · '
                        'First EMI ${_date(loan.firstEmiDate)}',
                      ),
                    ),
                    isThreeLine: true,
                    onTap: _busy ? null : () => _openSummary(loan),
                    trailing: PopupMenuButton<_LoanAction>(
                      tooltip: 'Loan actions',
                      enabled: !_busy,
                      onSelected: (action) {
                        switch (action) {
                          case _LoanAction.summary:
                            _openSummary(loan);
                            return;
                          case _LoanAction.edit:
                            _editLoan(loan);
                            return;
                          case _LoanAction.remove:
                            _deleteLoan(loan);
                            return;
                        }
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(
                          value: _LoanAction.summary,
                          child: Text('Loan summary'),
                        ),
                        PopupMenuItem(
                          value: _LoanAction.edit,
                          child: Text('Edit loan'),
                        ),
                        PopupMenuItem(
                          value: _LoanAction.remove,
                          child: Text('Remove loan'),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : _addLoan,
        icon: const Icon(Icons.add),
        label: const Text('Add loan'),
      ),
    );
  }
}

enum _LoanAction { summary, edit, remove }

String _date(DateTime date) => DateFormat('d MMM yyyy').format(date);

String _percentageShare(double amount, double total) =>
    '${(total <= 0 ? 0 : amount / total * 100).toStringAsFixed(1)}%';

String _formatCurrency(double amount) => NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: 2,
    ).format(amount);
