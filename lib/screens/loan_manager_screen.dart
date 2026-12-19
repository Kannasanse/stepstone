// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/finance_data.dart';
import 'loan_form_screen.dart';

typedef LoanChangeHandler = Future<bool> Function(List<FinanceLoan> loans);

class LoanManagerScreen extends StatefulWidget {
  const LoanManagerScreen({
    required this.initialLoans,
    required this.onChanged,
    super.key,
  });

  final List<FinanceLoan> initialLoans;
  final LoanChangeHandler onChanged;

  @override
  State<LoanManagerScreen> createState() => _LoanManagerScreenState();
}

class _LoanManagerScreenState extends State<LoanManagerScreen> {
  late List<FinanceLoan> _loans = [...widget.initialLoans];
  bool _busy = false;

  Future<void> _addLoan() async {
    if (_busy) return;
    final loan = await Navigator.of(context).push<FinanceLoan>(
      MaterialPageRoute(builder: (_) => const LoanFormScreen()),
    );
    if (loan == null || !mounted) return;
    await _saveLoans([..._loans, loan]);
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
  Widget build(BuildContext context) => Scaffold(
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
                        'Loan ${index + 1} · ${_formatCurrency(loan.principal)}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          '${_formatCurrency(loan.emiAmount)} monthly · '
                          '${loan.annualInterestRate}% p.a. · '
                          '${loan.tenureMonths} months\n'
                          'Starts ${_date(loan.startDate)} · '
                          'First EMI ${_date(loan.firstEmiDate)}',
                        ),
                      ),
                      isThreeLine: true,
                      trailing: IconButton(
                        tooltip: 'Remove loan',
                        onPressed: _busy ? null : () => _deleteLoan(loan),
                        icon: const Icon(Icons.delete_outline),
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

String _date(DateTime date) => DateFormat('d MMM yyyy').format(date);

String _formatCurrency(double amount) => NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: 2,
    ).format(amount);
