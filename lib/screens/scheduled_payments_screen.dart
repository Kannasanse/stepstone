// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/finance_data.dart';
import 'scheduled_payment_form_screen.dart';

typedef ScheduledPaymentChangeHandler = Future<bool> Function(
  List<FinanceScheduledPayment> payments,
);

class ScheduledPaymentsScreen extends StatefulWidget {
  const ScheduledPaymentsScreen({
    required this.initialPayments,
    required this.categories,
    required this.onChanged,
    this.maskAmounts = false,
    super.key,
  });

  final List<FinanceScheduledPayment> initialPayments;
  final List<FinanceCategory> categories;
  final ScheduledPaymentChangeHandler onChanged;
  final bool maskAmounts;

  @override
  State<ScheduledPaymentsScreen> createState() =>
      _ScheduledPaymentsScreenState();
}

class _ScheduledPaymentsScreenState extends State<ScheduledPaymentsScreen> {
  late List<FinanceScheduledPayment> _payments = [...widget.initialPayments];
  bool _busy = false;

  Future<void> _addPayment() async {
    if (_busy) return;
    final payment = await Navigator.of(context).push<FinanceScheduledPayment>(
      MaterialPageRoute(
        builder: (_) => ScheduledPaymentFormScreen(
          categories: widget.categories,
          maskAmounts: widget.maskAmounts,
        ),
      ),
    );
    if (payment == null || !mounted) return;
    await _savePayments([..._payments, payment]);
  }

  Future<void> _editPayment(FinanceScheduledPayment current) async {
    if (_busy) return;
    final payment = await Navigator.of(context).push<FinanceScheduledPayment>(
      MaterialPageRoute(
        builder: (_) => ScheduledPaymentFormScreen(
          categories: widget.categories,
          existing: current,
          maskAmounts: widget.maskAmounts,
        ),
      ),
    );
    if (payment == null || !mounted) return;
    await _savePayments([
      for (final item in _payments) item.id == payment.id ? payment : item,
    ]);
  }

  Future<void> _toggleActive(FinanceScheduledPayment payment) async {
    await _savePayments([
      for (final item in _payments)
        if (item.id == payment.id)
          item.copyWith(isActive: !item.isActive)
        else
          item,
    ]);
  }

  Future<void> _removePayment(FinanceScheduledPayment payment) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove scheduled payment?'),
        content: const Text(
          'Its unconfirmed draft will be removed. Saved transactions remain in your history.',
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
    await _savePayments(
      _payments.where((item) => item.id != payment.id).toList(),
    );
  }

  Future<void> _savePayments(List<FinanceScheduledPayment> payments) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (await widget.onChanged(payments) && mounted) {
        setState(() => _payments = payments);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalScheduled = _payments.fold<double>(
      0,
      (total, payment) => total + payment.amount,
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Scheduled payments')),
      body: _payments.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.event_repeat_outlined,
                      size: 52,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'No scheduled payments',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Add subscriptions and future payments. They stay as drafts until you confirm payment.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
              itemCount: _payments.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final payment = _payments[index];
                final amountLabel = widget.maskAmounts
                    ? '${(totalScheduled <= 0 ? 0 : payment.amount / totalScheduled * 100).toStringAsFixed(1)}% of scheduled payments'
                    : _currency(payment.amount);
                final category = widget.categories.firstWhere(
                  (item) => item.id == payment.categoryId,
                  orElse: () => FinanceCategory(
                    id: payment.categoryId,
                    name: 'Unavailable category',
                    kind: TransactionKind.expense,
                    subcategories: [payment.subcategory],
                  ),
                );
                final status = !payment.isActive
                    ? payment.recurrence == ScheduledPaymentRecurrence.oneTime
                        ? 'Paid'
                        : 'Paused'
                    : 'Next due ${_date(payment.nextDueDate)}';
                return Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                    leading: CircleAvatar(
                      backgroundColor:
                          Theme.of(context).colorScheme.tertiaryContainer,
                      child: Icon(
                        Icons.event_repeat_outlined,
                        color:
                            Theme.of(context).colorScheme.onTertiaryContainer,
                      ),
                    ),
                    title: Text(
                      payment.title,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(
                        '$amountLabel · '
                        '${_recurrenceLabel(payment.recurrence)} · '
                        '${category.name} / ${payment.subcategory}\n$status',
                      ),
                    ),
                    isThreeLine: true,
                    trailing: PopupMenuButton<_ScheduledPaymentAction>(
                      tooltip: 'Scheduled payment actions',
                      enabled: !_busy,
                      onSelected: (action) {
                        switch (action) {
                          case _ScheduledPaymentAction.edit:
                            _editPayment(payment);
                            return;
                          case _ScheduledPaymentAction.toggle:
                            _toggleActive(payment);
                            return;
                          case _ScheduledPaymentAction.remove:
                            _removePayment(payment);
                            return;
                        }
                      },
                      itemBuilder: (context) => [
                        const PopupMenuItem(
                          value: _ScheduledPaymentAction.edit,
                          child: Text('Edit'),
                        ),
                        if (payment.recurrence !=
                            ScheduledPaymentRecurrence.oneTime)
                          PopupMenuItem(
                            value: _ScheduledPaymentAction.toggle,
                            child: Text(
                              payment.isActive ? 'Pause' : 'Resume',
                            ),
                          ),
                        const PopupMenuItem(
                          value: _ScheduledPaymentAction.remove,
                          child: Text('Remove'),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : _addPayment,
        icon: const Icon(Icons.add),
        label: const Text('Add payment'),
      ),
    );
  }
}

enum _ScheduledPaymentAction { edit, toggle, remove }

String _recurrenceLabel(ScheduledPaymentRecurrence recurrence) =>
    switch (recurrence) {
      ScheduledPaymentRecurrence.oneTime => 'One-time',
      ScheduledPaymentRecurrence.daily => 'Daily',
      ScheduledPaymentRecurrence.monthly => 'Monthly',
      ScheduledPaymentRecurrence.yearly => 'Yearly',
    };

String _date(DateTime date) => DateFormat('d MMM yyyy').format(date);

String _currency(double amount) => NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: 2,
    ).format(amount);
