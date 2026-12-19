// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../models/finance_data.dart';

class LoanFormScreen extends StatefulWidget {
  const LoanFormScreen({super.key});

  @override
  State<LoanFormScreen> createState() => _LoanFormScreenState();
}

class _LoanFormScreenState extends State<LoanFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _principalController = TextEditingController();
  final _rateController = TextEditingController();
  final _tenureController = TextEditingController();
  late DateTime _startDate;
  late DateTime _firstEmiDate;

  @override
  void initState() {
    super.initState();
    _startDate = DateUtils.dateOnly(DateTime.now());
    _firstEmiDate = _addMonths(_startDate, 1);
    _principalController.addListener(_refreshPreview);
    _rateController.addListener(_refreshPreview);
    _tenureController.addListener(_refreshPreview);
  }

  @override
  void dispose() {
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
      id: const Uuid().v4(),
      principal: double.parse(_principalController.text.trim()),
      annualInterestRate: double.parse(_rateController.text.trim()),
      tenureMonths: int.parse(_tenureController.text.trim()),
      startDate: _startDate,
      firstEmiDate: _firstEmiDate,
    );
    Navigator.of(context).pop(loan);
  }

  @override
  Widget build(BuildContext context) {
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
      appBar: AppBar(title: const Text('Create loan')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            TextFormField(
              key: const ValueKey('loan-principal'),
              controller: _principalController,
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
                  'Estimated monthly EMI · ${_formatCurrency(preview)}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSecondaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              key: const ValueKey('save-loan'),
              onPressed: _firstEmiDate.isBefore(_startDate) ? null : _save,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
              ),
              child: const Text('Save loan'),
            ),
          ],
        ),
      ),
    );
  }
}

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
