import 'dart:async';

import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/finance_data.dart';
import '../models/upi_payment.dart';
import '../services/attachment_storage.dart';
import '../services/gemini_ai_service.dart';
import '../widgets/category_icon_pack.dart';
import '../widgets/image_attachment_preview.dart';

typedef UpiPayHandler = Future<bool> Function(
  FinanceTransaction transaction,
);

class TransactionFormScreen extends StatefulWidget {
  const TransactionFormScreen({
    required this.categories,
    this.geminiAiService,
    this.geminiSuggestionsEnabled = false,
    this.existing,
    this.confirmDraft = false,
    this.upiQr,
    this.initialCategoryId,
    this.budgets = const [],
    this.financialGoals = const [],
    this.maskAmounts = false,
    this.onUpiPay,
    super.key,
  });

  final List<FinanceCategory> categories;
  final GeminiAiService? geminiAiService;
  final bool geminiSuggestionsEnabled;
  final FinanceTransaction? existing;
  final bool confirmDraft;
  final UpiQrData? upiQr;
  final String? initialCategoryId;
  final List<FinanceBudget> budgets;
  final List<FinancialGoal> financialGoals;
  final bool maskAmounts;
  final UpiPayHandler? onUpiPay;

  @override
  State<TransactionFormScreen> createState() => _TransactionFormScreenState();
}

class _TransactionFormScreenState extends State<TransactionFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _notesController = TextEditingController();
  final _attachmentStorage = AttachmentStorage();
  Timer? _suggestionDebounce;

  late TransactionKind _kind;
  late String? _categoryId;
  String? _subcategory;
  late DateTime _occurredAt;
  late List<AttachmentRef> _attachments;
  late bool _isPaid;
  final List<AttachmentRef> _newAttachments = [];
  final Set<String> _manualBudgetIds = {};
  String? _financialGoalId;
  bool _busy = false;
  bool _saved = false;
  bool _suggestingCategory = false;
  String? _suggestionMessage;
  int _suggestionRequestId = 0;

  List<FinanceCategory> get _availableCategories =>
      widget.categories.where((item) => item.kind == _kind).toList();

  FinanceCategory? get _selectedCategory {
    for (final category in _availableCategories) {
      if (category.id == _categoryId) return category;
    }
    return null;
  }

  bool get _isFutureDated {
    final now = DateTime.now();
    final date = DateTime(_occurredAt.year, _occurredAt.month, _occurredAt.day);
    return date.isAfter(DateTime(now.year, now.month, now.day));
  }

  bool get _showPaidStatus {
    if (widget.confirmDraft) return false;
    final existing = widget.existing;
    if (existing?.loanId != null || existing?.scheduledPaymentId != null) {
      return false;
    }
    return _isFutureDated || existing?.isDraft == true;
  }

  bool get _saveAsUnpaidUpcoming {
    if (widget.confirmDraft) return false;
    final existing = widget.existing;
    if (existing?.loanId != null || existing?.scheduledPaymentId != null) {
      return existing?.isDraft ?? false;
    }
    return !_isPaid && (_isFutureDated || existing?.isDraft == true);
  }

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _kind = existing?.kind ?? TransactionKind.expense;
    _categoryId = existing?.categoryId ?? widget.initialCategoryId;
    _subcategory = existing?.subcategory;
    _occurredAt = existing?.occurredAt ?? DateTime.now();
    _attachments = [...?existing?.attachments];
    _isPaid = existing == null || !existing.isDraft;
    _amountController.text =
        existing?.amount.toString() ?? widget.upiQr?.amount?.toString() ?? '';
    _descriptionController.text = existing?.description ??
        widget.upiQr?.payeeName ??
        widget.upiQr?.payeeVpa ??
        '';
    _notesController.text = existing?.notes ?? '';
    _financialGoalId = existing?.financialGoalId;
    _manualBudgetIds.addAll(existing?.manualBudgetIds ?? const []);
    final hasRememberedCategory = _availableCategories
        .any((category) => category.id == widget.initialCategoryId);
    if (_selectedCategory == null) {
      final categories = _availableCategories;
      _categoryId = categories.isEmpty ? null : categories.first.id;
    }
    final subcategories = _selectedCategory?.subcategories ?? const <String>[];
    if (!subcategories.contains(_subcategory)) {
      _subcategory = subcategories.isEmpty ? null : subcategories.first;
    }
    if (widget.upiQr != null &&
        !hasRememberedCategory &&
        _descriptionController.text.trim().isNotEmpty) {
      _onTitleChanged(_descriptionController.text);
    }
  }

  @override
  void dispose() {
    if (!_saved) {
      for (final attachment in _newAttachments) {
        unawaited(_attachmentStorage.delete(attachment));
      }
    }
    _amountController.dispose();
    _descriptionController.dispose();
    _notesController.dispose();
    _suggestionDebounce?.cancel();
    super.dispose();
  }

  List<FinanceBudget> get _matchingBudgets {
    final categoryId = _categoryId;
    if (categoryId == null || _saveAsUnpaidUpcoming) return const [];
    return widget.budgets
        .where(
          (budget) =>
              budget.type.transactionKind == _kind &&
              budget.rangeFor(_occurredAt) != null &&
              budget.matchesCategory(categoryId),
        )
        .toList();
  }

  List<FinanceBudget> get _availableManualBudgets => widget.budgets
      .where(
        (budget) =>
            budget.type.transactionKind == _kind &&
            budget.rangeFor(_occurredAt) != null &&
            !_matchingBudgets.any((matched) => matched.id == budget.id),
      )
      .toList();

  void _onTitleChanged(String title) {
    _suggestionDebounce?.cancel();
    final requestId = ++_suggestionRequestId;
    if (widget.existing != null ||
        widget.confirmDraft ||
        !widget.geminiSuggestionsEnabled ||
        widget.geminiAiService == null ||
        title.trim().isEmpty) {
      if (_suggestingCategory || _suggestionMessage != null) {
        setState(() {
          _suggestingCategory = false;
          _suggestionMessage = null;
        });
      }
      return;
    }

    if (_suggestingCategory || _suggestionMessage != null) {
      setState(() {
        _suggestingCategory = false;
        _suggestionMessage = null;
      });
    }
    _suggestionDebounce = Timer(const Duration(milliseconds: 650), () {
      unawaited(_suggestCategory(title.trim(), requestId));
    });
  }

  Future<void> _suggestCategory(String title, int requestId) async {
    final service = widget.geminiAiService;
    if (service == null) return;
    setState(() {
      _suggestingCategory = true;
      _suggestionMessage = null;
    });
    try {
      final suggestion = await service.suggestTransactionCategory(
        data: FinanceData(
          transactions: const [],
          categories: widget.categories,
        ),
        title: title,
        kind: _kind,
      );
      if (!mounted ||
          requestId != _suggestionRequestId ||
          title != _descriptionController.text.trim()) {
        return;
      }
      FinanceCategory? category;
      if (suggestion != null) {
        for (final item in widget.categories) {
          if (item.kind == _kind && item.id == suggestion.categoryId) {
            category = item;
            break;
          }
        }
      }
      final subcategory = suggestion?.subcategory;
      setState(() {
        _suggestingCategory = false;
        if (category != null &&
            subcategory != null &&
            category.subcategories.contains(subcategory)) {
          _categoryId = category.id;
          _subcategory = subcategory;
          _suggestionMessage = 'Suggested from the transaction title.';
        } else {
          _suggestionMessage = 'No matching category suggestion.';
        }
      });
    } catch (error) {
      if (!mounted ||
          requestId != _suggestionRequestId ||
          title != _descriptionController.text.trim()) {
        return;
      }
      setState(() {
        _suggestingCategory = false;
        _suggestionMessage = error is GeminiAiException
            ? error.message
            : 'Could not get a category suggestion. Choose one manually.';
      });
    }
  }

  void _changeKind(TransactionKind? kind) {
    if (kind == null) return;
    _suggestionDebounce?.cancel();
    _suggestionRequestId++;
    setState(() {
      _kind = kind;
      _suggestingCategory = false;
      _suggestionMessage = null;
      final categories = _availableCategories;
      _categoryId = categories.isEmpty ? null : categories.first.id;
      final subcategories =
          _selectedCategory?.subcategories ?? const <String>[];
      _subcategory = subcategories.isEmpty ? null : subcategories.first;
    });
  }

  void _changeCategory(String? id) {
    if (id == null) return;
    _cancelCategorySuggestion();
    setState(() {
      _categoryId = id;
      final subcategories =
          _selectedCategory?.subcategories ?? const <String>[];
      _subcategory = subcategories.isEmpty ? null : subcategories.first;
    });
  }

  void _cancelCategorySuggestion() {
    _suggestionDebounce?.cancel();
    _suggestionRequestId++;
    if (!_suggestingCategory && _suggestionMessage == null) return;
    setState(() {
      _suggestingCategory = false;
      _suggestionMessage = null;
    });
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _occurredAt,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 3660)),
    );
    if (date != null) {
      setState(() {
        _occurredAt = DateTime(
          date.year,
          date.month,
          date.day,
          _occurredAt.hour,
          _occurredAt.minute,
        );
      });
    }
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_occurredAt),
    );
    if (time != null) {
      setState(() {
        _occurredAt = DateTime(
          _occurredAt.year,
          _occurredAt.month,
          _occurredAt.day,
          time.hour,
          time.minute,
        );
      });
    }
  }

  Future<void> _pickFiles() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await FilePicker.platform.pickFiles(allowMultiple: true);
      if (result == null) return;
      for (final file in result.files) {
        final path = file.path;
        if (path == null) {
          throw StateError('The selected file could not be opened.');
        }
        final attachment = await _attachmentStorage.copyIntoAppStorage(
          sourcePath: path,
          name: file.name,
          isImage: _isImageName(file.name),
        );
        _addAttachment(attachment);
      }
    } catch (error) {
      if (mounted) _showMessage('Could not add the selected file: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickPhotos() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final photos = await ImagePicker().pickMultiImage();
      for (final photo in photos) {
        final name = photo.name;
        final attachment = await _attachmentStorage.copyIntoAppStorage(
          sourcePath: photo.path,
          name: name,
          isImage: true,
        );
        _addAttachment(attachment);
      }
    } catch (error) {
      if (mounted) _showMessage('Could not add the selected photo: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _removeAttachment(AttachmentRef attachment) {
    setState(() => _attachments.remove(attachment));
    if (_newAttachments.remove(attachment)) {
      unawaited(_attachmentStorage.delete(attachment));
    }
  }

  void _addAttachment(AttachmentRef attachment) {
    _newAttachments.add(attachment);
    if (mounted) {
      setState(() => _attachments.add(attachment));
    } else {
      unawaited(_attachmentStorage.delete(attachment));
    }
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final result = _createTransaction();
    _saved = true;
    Navigator.of(context).pop(result);
  }

  FinanceTransaction _createTransaction() {
    final amount = double.parse(_amountController.text.trim());
    final category = _selectedCategory!;
    return FinanceTransaction.create(
      id: widget.existing?.id,
      kind: _kind,
      amount: amount,
      categoryId: category.id,
      subcategory: _subcategory!,
      description: _descriptionController.text.trim(),
      notes: _notesController.text.trim(),
      occurredAt: _occurredAt,
      attachments: _attachments,
      isDraft: _saveAsUnpaidUpcoming,
      loanId: widget.existing?.loanId,
      loanInstallmentIndex: widget.existing?.loanInstallmentIndex,
      scheduledPaymentId: widget.existing?.scheduledPaymentId,
      scheduledPaymentOccurrence: widget.existing?.scheduledPaymentOccurrence,
      financialGoalId: _financialGoalId,
      manualBudgetIds: _manualBudgetIds
          .where(
            (id) => widget.budgets.any(
              (budget) =>
                  budget.id == id &&
                  budget.type.transactionKind == _kind &&
                  budget.rangeFor(_occurredAt) != null,
            ),
          )
          .toList(),
    );
  }

  Future<void> _payWithUpi() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    if (widget.upiQr?.hasAmountParameter == true &&
        widget.upiQr?.amount == null) {
      _showMessage('The QR code contains an invalid amount.');
      return;
    }
    final onUpiPay = widget.onUpiPay;
    if (onUpiPay == null) {
      _showMessage('UPI payment is not available right now.');
      return;
    }
    setState(() => _busy = true);
    try {
      final transaction = _createTransaction();
      if (await onUpiPay(transaction) && mounted) {
        _saved = true;
        Navigator.of(context).pop(transaction);
      }
    } catch (error) {
      if (mounted) _showMessage('Could not start the UPI payment: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Widget? _buildFinancialLinks() {
    if (widget.budgets.isEmpty && widget.financialGoals.isEmpty) return null;
    final matches = _matchingBudgets;
    final manualOptions = _availableManualBudgets;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Budget & goal links',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            if (widget.budgets.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                matches.isEmpty
                    ? 'No budget matches this transaction automatically.'
                    : 'Matched budgets: ${matches.map((budget) => budget.name).join(', ')}',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
              for (final budget in manualOptions)
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: _manualBudgetIds.contains(budget.id),
                  title: Text(budget.name),
                  subtitle: Text(
                    'Manually include in this ${budget.type.label.toLowerCase()} budget',
                  ),
                  onChanged: (selected) => setState(() {
                    if (selected == true) {
                      _manualBudgetIds.add(budget.id);
                    } else {
                      _manualBudgetIds.remove(budget.id);
                    }
                  }),
                ),
              if (manualOptions.isEmpty && matches.isNotEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 5),
                  child: Text(
                    'All eligible budgets already match automatically.',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
            ],
            if (widget.financialGoals.isNotEmpty) ...[
              if (widget.budgets.isNotEmpty) const SizedBox(height: 10),
              DropdownButtonFormField<String?>(
                key: ValueKey('transaction-goal-$_financialGoalId'),
                initialValue: _financialGoalId,
                decoration: const InputDecoration(labelText: 'Financial goal'),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('No goal'),
                  ),
                  ...widget.financialGoals.map(
                    (goal) => DropdownMenuItem<String?>(
                      value: goal.id,
                      child: Text(goal.name),
                    ),
                  ),
                ],
                onChanged: (value) => setState(() => _financialGoalId = value),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'Linked transaction amounts count toward goal progress.',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final categories = _availableCategories;
    final subcategories = _selectedCategory?.subcategories ?? const <String>[];
    final existing = widget.existing != null;
    final upiQr = widget.upiQr;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.confirmDraft
              ? 'Review payment'
              : existing
                  ? 'Edit transaction'
                  : 'New transaction',
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            if (upiQr == null)
              SegmentedButton<TransactionKind>(
                segments: const [
                  ButtonSegment(
                    value: TransactionKind.expense,
                    label: Text('Expense'),
                    icon: Icon(Icons.north_east_rounded),
                  ),
                  ButtonSegment(
                    value: TransactionKind.income,
                    label: Text('Income'),
                    icon: Icon(Icons.south_west_rounded),
                  ),
                ],
                selected: {_kind},
                onSelectionChanged: (selection) => _changeKind(selection.first),
              ),
            if (upiQr != null) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        upiQr.payeeName ?? 'UPI vendor',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      if (upiQr.payeeVpa != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text('UPI ID: ${upiQr.payeeVpa}'),
                        ),
                      if (upiQr.merchantCode != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text('Merchant code: ${upiQr.merchantCode}'),
                        ),
                      const SizedBox(height: 6),
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        childrenPadding: EdgeInsets.zero,
                        title: const Text('Show scanned QR data'),
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: SelectableText(upiQr.raw),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (upiQr.hasAmountParameter && upiQr.amount == null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'This QR code contains an invalid amount. It cannot be '
                    'launched safely.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 14),
            ],
            const SizedBox(height: 22),
            TextFormField(
              key: const ValueKey('transaction-amount'),
              controller: _amountController,
              obscureText: widget.maskAmounts,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Amount',
                prefixText: '₹ ',
                hintText: '0.00',
              ),
              readOnly: upiQr?.amount != null,
              validator: (value) {
                final amount = double.tryParse(value?.trim() ?? '');
                if (amount == null || !amount.isFinite || amount <= 0) {
                  return 'Enter an amount greater than zero';
                }
                return null;
              },
            ),
            if (upiQr != null && !upiQr.hasAmountParameter)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('This amount will be prefilled in your UPI app.'),
                ),
              ),
            const SizedBox(height: 14),
            TextFormField(
              key: const ValueKey('transaction-title'),
              controller: _descriptionController,
              textCapitalization: TextCapitalization.sentences,
              onChanged: _onTitleChanged,
              decoration: const InputDecoration(
                labelText: 'Title',
                hintText: 'What was this transaction for?',
              ),
              validator: (value) =>
                  value?.trim().isEmpty ?? true ? 'Enter a title' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              key: const ValueKey('transaction-notes'),
              controller: _notesController,
              textCapitalization: TextCapitalization.sentences,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
                hintText: 'Add any extra details',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 14),
            _CategorySuggestionGlow(
              isLoading: _suggestingCategory,
              child: Column(
                children: [
                  DropdownButtonFormField<String>(
                    key: ValueKey('category-$_categoryId'),
                    initialValue: _categoryId,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: categories
                        .map(
                          (category) => DropdownMenuItem(
                            value: category.id,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CategoryIconView(
                                  iconKey: category.iconKey,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Text(category.name),
                              ],
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: _changeCategory,
                    validator: (value) =>
                        value == null ? 'Choose a category' : null,
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    key: ValueKey('subcategory-$_subcategory'),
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
                                  iconKey:
                                      _selectedCategory!.iconKeyForSubcategory(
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
                    onChanged: (value) {
                      _cancelCategorySuggestion();
                      setState(() => _subcategory = value);
                    },
                    validator: (value) =>
                        value == null ? 'Choose a subcategory' : null,
                  ),
                ],
              ),
            ),
            if (_suggestionMessage != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _suggestionMessage!,
                  style: TextStyle(
                    color: _suggestionMessage ==
                            'Suggested from the transaction title.'
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ),
            if (_suggestingCategory)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Finding a category suggestion…',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            if (_buildFinancialLinks() case final financialLinks?) ...[
              const SizedBox(height: 14),
              financialLinks,
            ],
            const SizedBox(height: 14),
            const SizedBox(height: 6),
            const Text(
              'Date & time · defaults to now',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.calendar_today_outlined, size: 18),
                    label: Text(_dateLabel(_occurredAt)),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: _pickTime,
                  icon: const Icon(Icons.schedule, size: 18),
                  label: Text(_timeLabel(_occurredAt)),
                ),
              ],
            ),
            if (_showPaidStatus && upiQr == null)
              SwitchListTile.adaptive(
                key: const ValueKey('transaction-paid-status'),
                contentPadding: EdgeInsets.zero,
                value: _isPaid,
                onChanged: (value) => setState(() => _isPaid = value),
                title: const Text('Paid'),
                subtitle: Text(
                  _isPaid
                      ? 'This will be recorded as a transaction.'
                      : 'This stays unpaid and appears in upcoming payments.',
                ),
              ),
            const SizedBox(height: 20),
            if (upiQr == null)
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Attachments',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _busy ? null : _pickPhotos,
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: const Text('Photo'),
                  ),
                  TextButton.icon(
                    onPressed: _busy ? null : _pickFiles,
                    icon: const Icon(Icons.attach_file, size: 18),
                    label: const Text('File'),
                  ),
                ],
              ),
            if (upiQr == null && _attachments.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  'Add receipts or other files if you need them.',
                  style: TextStyle(color: Color(0xFF747B76), fontSize: 12),
                ),
              )
            else if (upiQr == null)
              ..._attachments.map(
                (attachment) => attachment.isImage
                    ? Padding(
                        key: ValueKey(
                          'attachment-image-row-${attachment.path}',
                        ),
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: ImageAttachmentThumbnail(
                            attachment: attachment,
                            onRemove: () => _removeAttachment(attachment),
                          ),
                        ),
                      )
                    : ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: const Icon(Icons.insert_drive_file_outlined),
                        title: Text(
                          attachment.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: IconButton(
                          tooltip: 'Remove attachment',
                          onPressed: () => _removeAttachment(attachment),
                          icon: const Icon(Icons.close, size: 18),
                        ),
                      ),
              ),
            const SizedBox(height: 24),
            FilledButton(
              key: const ValueKey('save-transaction-button'),
              onPressed: _busy
                  ? null
                  : upiQr == null
                      ? _save
                      : _payWithUpi,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: Text(
                _busy && upiQr != null
                    ? 'Opening UPI app…'
                    : upiQr != null
                        ? 'Pay with UPI'
                        : widget.confirmDraft
                            ? 'Confirm payment'
                            : existing
                                ? 'Save changes'
                                : 'Save transaction',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategorySuggestionGlow extends StatefulWidget {
  const _CategorySuggestionGlow({
    required this.isLoading,
    required this.child,
  });

  final bool isLoading;
  final Widget child;

  @override
  State<_CategorySuggestionGlow> createState() =>
      _CategorySuggestionGlowState();
}

class _CategorySuggestionGlowState extends State<_CategorySuggestionGlow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    duration: const Duration(milliseconds: 1100),
    vsync: this,
  );

  @override
  void initState() {
    super.initState();
    if (widget.isLoading) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant _CategorySuggestionGlow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isLoading == oldWidget.isLoading) return;
    if (widget.isLoading) {
      _controller.repeat();
    } else {
      _controller.stop();
      _controller.reset();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final scheme = Theme.of(context).colorScheme;
          final progress = _controller.value;
          return Container(
            padding: EdgeInsets.all(widget.isLoading ? 2 : 0),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: widget.isLoading
                  ? null
                  : Border.all(color: scheme.outlineVariant),
              gradient: widget.isLoading
                  ? LinearGradient(
                      begin: Alignment(-2 + progress * 4, 0),
                      end: Alignment(-1 + progress * 4, 0),
                      colors: [
                        scheme.tertiary,
                        scheme.primary,
                        scheme.tertiary,
                      ],
                    )
                  : null,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: child,
              ),
            ),
          );
        },
        child: widget.child,
      );
}

bool _isImageName(String name) {
  final extension = name.split('.').last.toLowerCase();
  return const {
    'jpg',
    'jpeg',
    'png',
    'gif',
    'webp',
    'heic',
  }.contains(extension);
}

String _dateLabel(DateTime date) =>
    '${date.day} ${_monthShort(date.month)} ${date.year}';

String _timeLabel(DateTime date) {
  final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
  final minute = date.minute.toString().padLeft(2, '0');
  return '$hour:$minute ${date.hour < 12 ? 'AM' : 'PM'}';
}

String _monthShort(int month) => const [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ][month - 1];
