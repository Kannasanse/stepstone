// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../models/finance_data.dart';
import '../widgets/category_icon_pack.dart';

class ScheduledPaymentFormScreen extends StatefulWidget {
  const ScheduledPaymentFormScreen({
    required this.categories,
    this.existing,
    this.maskAmounts = false,
    super.key,
  });

  final List<FinanceCategory> categories;
  final FinanceScheduledPayment? existing;
  final bool maskAmounts;

  @override
  State<ScheduledPaymentFormScreen> createState() =>
      _ScheduledPaymentFormScreenState();
}

class _ScheduledPaymentFormScreenState
    extends State<ScheduledPaymentFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _amountController = TextEditingController();

  late String? _categoryId;
  String? _subcategory;
  late ScheduledPaymentRecurrence _recurrence;
  late DateTime _startDate;
  late DateTime _nextDueDate;

  List<FinanceCategory> get _expenseCategories => widget.categories
      .where((category) => category.kind == TransactionKind.expense)
      .toList();

  FinanceCategory? get _selectedCategory {
    for (final category in _expenseCategories) {
      if (category.id == _categoryId) return category;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _titleController.text = existing?.title ?? '';
    _amountController.text = existing?.amount.toString() ?? '';
    _categoryId = existing?.categoryId;
    _subcategory = existing?.subcategory;
    _recurrence = existing?.recurrence ?? ScheduledPaymentRecurrence.oneTime;
    _startDate = existing?.startDate ?? _dateOnly(DateTime.now());
    _nextDueDate = existing?.nextDueDate ?? _startDate;
    if (_selectedCategory == null) {
      _categoryId =
          _expenseCategories.isEmpty ? null : _expenseCategories.first.id;
    }
    final subcategories = _selectedCategory?.subcategories ?? const <String>[];
    if (!subcategories.contains(_subcategory)) {
      _subcategory = subcategories.isEmpty ? null : subcategories.first;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  void _changeCategory(String? id) {
    if (id == null) return;
    setState(() {
      _categoryId = id;
      final subcategories =
          _selectedCategory?.subcategories ?? const <String>[];
      _subcategory = subcategories.isEmpty ? null : subcategories.first;
    });
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _nextDueDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date == null) return;
    setState(() {
      _startDate = _dateOnly(date);
      _nextDueDate = _startDate;
    });
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final amount = double.parse(_amountController.text.trim());
    final payment = FinanceScheduledPayment(
      id: widget.existing?.id ?? const Uuid().v4(),
      title: _titleController.text,
      amount: amount,
      categoryId: _categoryId!,
      subcategory: _subcategory!,
      recurrence: _recurrence,
      startDate: _startDate,
      nextDueDate: _nextDueDate,
      isActive: widget.existing?.isActive ?? true,
    );
    Navigator.of(context).pop(payment);
  }

  @override
  Widget build(BuildContext context) {
    final categories = _expenseCategories;
    final subcategories = _selectedCategory?.subcategories ?? const <String>[];
    final editing = widget.existing != null;

    return Scaffold(
      appBar: AppBar(
        title:
            Text(editing ? 'Edit scheduled payment' : 'New scheduled payment'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            TextFormField(
              key: const ValueKey('scheduled-payment-title'),
              controller: _titleController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Title',
                hintText: 'e.g. Internet subscription',
              ),
              validator: (value) =>
                  value?.trim().isEmpty ?? true ? 'Enter a title' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              key: const ValueKey('scheduled-payment-amount'),
              controller: _amountController,
              obscureText: widget.maskAmounts,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Amount',
                prefixText: '₹ ',
                hintText: '0.00',
              ),
              validator: (value) {
                final amount = double.tryParse(value?.trim() ?? '');
                if (amount == null || !amount.isFinite || amount <= 0) {
                  return 'Enter an amount greater than zero';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              key: const ValueKey('scheduled-payment-category'),
              initialValue: _categoryId,
              decoration: const InputDecoration(labelText: 'Category'),
              items: categories
                  .map(
                    (category) => DropdownMenuItem(
                      value: category.id,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CategoryIconView(iconKey: category.iconKey, size: 20),
                          const SizedBox(width: 8),
                          Text(category.name),
                        ],
                      ),
                    ),
                  )
                  .toList(),
              onChanged: _changeCategory,
              validator: (value) => value == null ? 'Choose a category' : null,
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              key: const ValueKey('scheduled-payment-subcategory'),
              initialValue: _subcategory,
              decoration: const InputDecoration(labelText: 'Subcategory'),
              items: subcategories
                  .map(
                    (name) => DropdownMenuItem(
                      value: name,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CategoryIconView(
                            iconKey: _selectedCategory!.iconKeyForSubcategory(
                              name,
                            ),
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Text(name),
                        ],
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (value) => setState(() => _subcategory = value),
              validator: (value) =>
                  value == null ? 'Choose a subcategory' : null,
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<ScheduledPaymentRecurrence>(
              key: const ValueKey('scheduled-payment-recurrence'),
              initialValue: _recurrence,
              decoration: const InputDecoration(labelText: 'Recurrence'),
              items: ScheduledPaymentRecurrence.values
                  .map(
                    (recurrence) => DropdownMenuItem(
                      value: recurrence,
                      child: Text(_recurrenceLabel(recurrence)),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) setState(() => _recurrence = value);
              },
            ),
            const SizedBox(height: 20),
            const Text(
              'First payment date',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const ValueKey('scheduled-payment-date'),
              onPressed: _pickDate,
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(DateFormat('d MMM yyyy').format(_nextDueDate)),
            ),
            const SizedBox(height: 10),
            Text(
              _recurrence == ScheduledPaymentRecurrence.oneTime
                  ? 'A draft will be prepared on this date.'
                  : 'A new draft will be prepared for each due date. '
                      'It becomes a transaction only after you review and confirm payment.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _save,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
              ),
              child: Text(
                editing ? 'Save scheduled payment' : 'Add scheduled payment',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _recurrenceLabel(ScheduledPaymentRecurrence recurrence) =>
    switch (recurrence) {
      ScheduledPaymentRecurrence.oneTime => 'One-time',
      ScheduledPaymentRecurrence.daily => 'Daily',
      ScheduledPaymentRecurrence.monthly => 'Monthly',
      ScheduledPaymentRecurrence.yearly => 'Yearly',
    };

DateTime _dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);
