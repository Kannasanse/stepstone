// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../models/finance_data.dart';
import '../services/loan_amortization.dart';

class LoanFormScreen extends StatefulWidget {
  const LoanFormScreen({
    this.existing,
    this.transactions = const [],
    this.maskAmounts = false,
    super.key,
  });

  final FinanceLoan? existing;
  final List<FinanceTransaction> transactions;
  final bool maskAmounts;

  @override
  State<LoanFormScreen> createState() => _LoanFormScreenState();
}

class _LoanFormScreenState extends State<LoanFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _principalController = TextEditingController();
  final _rateController = TextEditingController();
  final _tenureController = TextEditingController();
  late List<LoanPreclosure> _preclosures;
  late DateTime _startDate;
  late DateTime _firstEmiDate;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameController.text = existing?.name ?? '';
    _descriptionController.text = existing?.description ?? '';
    _principalController.text = existing?.principal.toString() ?? '';
    _rateController.text = existing?.annualInterestRate.toString() ?? '';
    _tenureController.text = existing?.tenureMonths.toString() ?? '';
    _preclosures = [...?existing?.preclosures];
    _startDate = existing?.startDate ?? DateUtils.dateOnly(DateTime.now());
    _firstEmiDate = existing?.firstEmiDate ?? _addMonths(_startDate, 1);
    _nameController.addListener(_refreshPreview);
    _principalController.addListener(_refreshPreview);
    _rateController.addListener(_refreshPreview);
    _tenureController.addListener(_refreshPreview);
  }

  @override
  void dispose() {
    _nameController
      ..removeListener(_refreshPreview)
      ..dispose();
    _descriptionController.dispose();
    _principalController
      ..removeListener(_refreshPreview)
      ..dispose();
    _rateController
      ..removeListener(_refreshPreview)
      ..dispose();
    _tenureController
      ..removeListener(_refreshPreview)
      ..dispose();
    super.dispose();
  }

  void _refreshPreview() {
    if (mounted) setState(() {});
  }

  Future<void> _pickDate({required bool firstEmi}) async {
    final initialDate = firstEmi ? _firstEmiDate : _startDate;
    final selected = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );
    if (selected == null || !mounted) return;
    setState(() {
      if (firstEmi) {
        _firstEmiDate = DateUtils.dateOnly(selected);
      } else {
        _startDate = DateUtils.dateOnly(selected);
      }
    });
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final loan = FinanceLoan(
      id: widget.existing?.id ?? const Uuid().v4(),
      name: _nameController.text.trim(),
      description: _descriptionController.text.trim(),
      principal: double.parse(_principalController.text.trim()),
      annualInterestRate: double.parse(_rateController.text.trim()),
      tenureMonths: int.parse(_tenureController.text.trim()),
      startDate: _startDate,
      firstEmiDate: _firstEmiDate,
      preclosures: _preclosures,
    );
    try {
      LoanAmortization.calculate(
        loan,
        transactions: widget.transactions,
      );
    } on FormatException catch (error) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
      return;
    }
    Navigator.of(context).pop(loan);
  }

  FinanceLoan? _currentLoan() {
    final principal = double.tryParse(_principalController.text.trim());
    final rate = double.tryParse(_rateController.text.trim());
    final tenure = int.tryParse(_tenureController.text.trim());
    if (principal == null ||
        rate == null ||
        tenure == null ||
        !principal.isFinite ||
        !rate.isFinite ||
        principal <= 0 ||
        rate < 0 ||
        tenure < 1 ||
        tenure > 600 ||
        _firstEmiDate.isBefore(_startDate)) {
      return null;
    }
    return FinanceLoan(
      id: widget.existing?.id ?? 'preview',
      name: _nameController.text.trim().isEmpty
          ? 'Loan'
          : _nameController.text.trim(),
      description: _descriptionController.text.trim(),
      principal: principal,
      annualInterestRate: rate,
      tenureMonths: tenure,
      startDate: _startDate,
      firstEmiDate: _firstEmiDate,
      preclosures: _preclosures,
    );
  }

  Future<void> _addPreclosure(FinanceLoan loan) async {
    final preclosure = await showDialog<LoanPreclosure>(
      context: context,
      builder: (context) => _AddPreclosureDialog(
        loan: loan,
        transactions: widget.transactions,
        maskAmounts: widget.maskAmounts,
      ),
    );
    if (preclosure != null && mounted) {
      setState(() => _preclosures = [..._preclosures, preclosure]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentLoan = _currentLoan();
    final principal = double.tryParse(_principalController.text.trim());
    final rate = double.tryParse(_rateController.text.trim());
    final tenure = int.tryParse(_tenureController.text.trim());
    final preview = principal != null &&
            rate != null &&
            tenure != null &&
            principal > 0 &&
            rate >= 0 &&
            tenure > 0
        ? FinanceLoan(
            id: 'preview',
            principal: principal,
            annualInterestRate: rate,
            tenureMonths: tenure,
            startDate: _startDate,
            firstEmiDate: _firstEmiDate,
          ).emiAmount
        : null;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'Create loan' : 'Edit loan'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            TextFormField(
              key: const ValueKey('loan-name'),
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Loan name'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Enter a loan name'
                  : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              key: const ValueKey('loan-description'),
              controller: _descriptionController,
              textCapitalization: TextCapitalization.sentences,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              key: const ValueKey('loan-principal'),
              controller: _principalController,
              obscureText: widget.maskAmounts,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Principal',
                prefixText: '₹ ',
              ),
              validator: (value) {
                final number = double.tryParse(value?.trim() ?? '');
                if (number == null || !number.isFinite || number <= 0) {
                  return 'Enter a principal greater than zero';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              key: const ValueKey('loan-interest-rate'),
              controller: _rateController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Annual interest rate',
                suffixText: '% p.a.',
              ),
              validator: (value) {
                final number = double.tryParse(value?.trim() ?? '');
                if (number == null || !number.isFinite || number < 0) {
                  return 'Enter a valid non-negative interest rate';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              key: const ValueKey('loan-tenure'),
              controller: _tenureController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Tenure',
                suffixText: 'months',
              ),
              validator: (value) {
                final number = int.tryParse(value?.trim() ?? '');
                if (number == null || number < 1 || number > 600) {
                  return 'Enter a tenure from 1 to 600 months';
                }
                return null;
              },
            ),
            const SizedBox(height: 20),
            _DateField(
              label: 'Loan start date',
              date: _startDate,
              onTap: () => _pickDate(firstEmi: false),
            ),
            const SizedBox(height: 10),
            _DateField(
              label: 'First EMI due date',
              date: _firstEmiDate,
              onTap: () => _pickDate(firstEmi: true),
            ),
            if (_firstEmiDate.isBefore(_startDate))
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'First EMI due date cannot be before the loan start date.',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            if (preview != null) ...[
              const SizedBox(height: 18),
              Container(
                key: const ValueKey('loan-emi-preview'),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  'Estimated monthly EMI · ${widget.maskAmounts ? _percentageOfPrincipal(preview, principal!) : _formatCurrency(preview)}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSecondaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
            if (widget.existing != null) ...[
              const SizedBox(height: 20),
              const Divider(),
              const SizedBox(height: 8),
              Text(
                'Preclosures',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                'Record extra principal payments and choose how the remaining schedule is adjusted.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              if (_preclosures.isEmpty)
                const Text('No preclosures recorded.')
              else
                for (final preclosure in _preclosures)
                  Card(
                    child: ListTile(
                      key: ValueKey('preclosure-${preclosure.id}'),
                      leading: const Icon(Icons.payments_outlined),
                      title: Text(
                        widget.maskAmounts
                            ? _percentageOfPrincipal(
                                preclosure.amount,
                                currentLoan?.principal ??
                                    double.tryParse(
                                      _principalController.text.trim(),
                                    ) ??
                                    0,
                              )
                            : _formatCurrency(preclosure.amount),
                      ),
                      subtitle: Text(
                        '${DateFormat('d MMM yyyy').format(preclosure.date)} · '
                        '${_adjustmentLabel(preclosure.adjustment)}',
                      ),
                      trailing: IconButton(
                        tooltip: 'Remove preclosure',
                        onPressed: () => setState(
                          () => _preclosures.removeWhere(
                            (item) => item.id == preclosure.id,
                          ),
                        ),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ),
                  ),
              if (currentLoan != null)
                OutlinedButton.icon(
                  key: const ValueKey('add-preclosure'),
                  onPressed: () => _addPreclosure(currentLoan),
                  icon: const Icon(Icons.add),
                  label: const Text('Add preclosure'),
                ),
              if (currentLoan != null)
                Builder(
                  builder: (context) {
                    try {
                      LoanAmortization.calculate(
                        currentLoan,
                        transactions: widget.transactions,
                      );
                      return const SizedBox.shrink();
                    } on FormatException catch (error) {
                      return Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          error.message,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      );
                    }
                  },
                ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              key: const ValueKey('save-loan'),
              onPressed: _firstEmiDate.isBefore(_startDate) ? null : _save,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
              ),
              child: Text(
                widget.existing == null ? 'Save loan' : 'Save changes',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddPreclosureDialog extends StatefulWidget {
  const _AddPreclosureDialog({
    required this.loan,
    required this.transactions,
    required this.maskAmounts,
  });

  final FinanceLoan loan;
  final List<FinanceTransaction> transactions;
  final bool maskAmounts;

  @override
  State<_AddPreclosureDialog> createState() => _AddPreclosureDialogState();
}

class _AddPreclosureDialogState extends State<_AddPreclosureDialog> {
  final _amountController = TextEditingController();
  late DateTime _date;
  PreclosureAdjustment _adjustment = PreclosureAdjustment.reduceTenure;

  @override
  void initState() {
    super.initState();
    final today = DateUtils.dateOnly(DateTime.now());
    final start = DateUtils.dateOnly(widget.loan.startDate);
    final lastEmi = DateUtils.dateOnly(
      widget.loan.emiDateForInstallment(widget.loan.tenureMonths - 1),
    );
    _date = today.isBefore(start)
        ? start
        : today.isAfter(lastEmi)
            ? lastEmi
            : today;
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  LoanPreclosure? _candidate() {
    final amount = double.tryParse(_amountController.text.trim());
    if (amount == null || !amount.isFinite || amount <= 0) return null;
    return LoanPreclosure(
      id: const Uuid().v4(),
      amount: amount,
      date: _date,
      adjustment: _adjustment,
    );
  }

  Future<void> _pickDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateUtils.dateOnly(widget.loan.startDate),
      lastDate: widget.loan.emiDateForInstallment(widget.loan.tenureMonths - 1),
    );
    if (selected != null && mounted) {
      setState(() => _date = DateUtils.dateOnly(selected));
    }
  }

  @override
  Widget build(BuildContext context) {
    final candidate = _candidate();
    LoanPreclosureImpact? impact;
    String? previewError;
    if (candidate != null) {
      try {
        impact = LoanAmortization.previewPreclosure(
          widget.loan,
          candidate,
          transactions: widget.transactions,
        );
      } on FormatException catch (error) {
        previewError = error.message;
      }
    }

    return AlertDialog(
      title: const Text('Add preclosure'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const ValueKey('preclosure-amount'),
              controller: _amountController,
              obscureText: widget.maskAmounts,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Preclosure amount',
                prefixText: '₹ ',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const ValueKey('preclosure-date'),
              onPressed: _pickDate,
              icon: const Icon(Icons.calendar_month_outlined),
              label: Text(DateFormat('d MMM yyyy').format(_date)),
            ),
            const SizedBox(height: 12),
            const Text(
              'Adjustment preference',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Reduce Tenure'),
                  selected: _adjustment == PreclosureAdjustment.reduceTenure,
                  onSelected: (_) => setState(
                    () => _adjustment = PreclosureAdjustment.reduceTenure,
                  ),
                ),
                ChoiceChip(
                  label: const Text('Reduce EMI'),
                  selected: _adjustment == PreclosureAdjustment.reduceEmi,
                  onSelected: (_) => setState(
                    () => _adjustment = PreclosureAdjustment.reduceEmi,
                  ),
                ),
              ],
            ),
            if (impact != null) ...[
              const SizedBox(height: 12),
              Text(
                _adjustment == PreclosureAdjustment.reduceTenure
                    ? 'Tenure reduced by ${impact.monthsReduced} months'
                    : 'EMI reduced by ${widget.maskAmounts ? _percentageOfPrincipal(impact.emiReduction, widget.loan.principal) : _formatCurrency(impact.emiReduction)} per month',
              ),
              const SizedBox(height: 4),
              Text(
                  'Updated balance: ${widget.maskAmounts ? _percentageOfPrincipal(impact.updatedBalance, widget.loan.principal) : _formatCurrency(impact.updatedBalance)}'),
              Text(
                'Total interest savings: ${widget.maskAmounts ? _percentageOfPrincipal(impact.interestSavings, widget.loan.principal) : _formatCurrency(impact.interestSavings)}',
              ),
            ],
            if (previewError != null) ...[
              const SizedBox(height: 12),
              Text(
                previewError,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('save-preclosure'),
          onPressed: impact == null || candidate == null
              ? null
              : () => Navigator.of(context).pop(candidate),
          child: const Text('Add preclosure'),
        ),
      ],
    );
  }
}

String _adjustmentLabel(PreclosureAdjustment adjustment) =>
    switch (adjustment) {
      PreclosureAdjustment.reduceTenure => 'Reduce Tenure',
      PreclosureAdjustment.reduceEmi => 'Reduce EMI',
    };

class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.date,
    required this.onTap,
  });

  final String label;
  final DateTime date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        onPressed: onTap,
        icon: const Icon(Icons.calendar_month_outlined),
        label: Text('$label · ${DateFormat('d MMM yyyy').format(date)}'),
      );
}

DateTime _addMonths(DateTime date, int months) {
  final targetMonth = DateTime(date.year, date.month + months, 1);
  final lastDay = DateTime(targetMonth.year, targetMonth.month + 1, 0).day;
  return DateTime(
    targetMonth.year,
    targetMonth.month,
    date.day <= lastDay ? date.day : lastDay,
  );
}

String _formatCurrency(double amount) => NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: 2,
    ).format(amount);

String _percentageOfPrincipal(double amount, double principal) =>
    '${(principal <= 0 ? 0 : amount / principal * 100).toStringAsFixed(1)}% of principal';
