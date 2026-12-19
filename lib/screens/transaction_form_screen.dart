import 'dart:async';

import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/finance_data.dart';
import '../services/attachment_storage.dart';
import '../widgets/category_icon_pack.dart';
import '../widgets/image_attachment_preview.dart';

class TransactionFormScreen extends StatefulWidget {
  const TransactionFormScreen({
    required this.categories,
    this.existing,
    this.confirmDraft = false,
    super.key,
  });

  final List<FinanceCategory> categories;
  final FinanceTransaction? existing;
  final bool confirmDraft;

  @override
  State<TransactionFormScreen> createState() => _TransactionFormScreenState();
}

class _TransactionFormScreenState extends State<TransactionFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _attachmentStorage = AttachmentStorage();

  late TransactionKind _kind;
  late String? _categoryId;
  String? _subcategory;
  late DateTime _occurredAt;
  late List<AttachmentRef> _attachments;
  final List<AttachmentRef> _newAttachments = [];
  bool _busy = false;
  bool _saved = false;

  List<FinanceCategory> get _availableCategories =>
      widget.categories.where((item) => item.kind == _kind).toList();

  FinanceCategory? get _selectedCategory {
    for (final category in _availableCategories) {
      if (category.id == _categoryId) return category;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _kind = existing?.kind ?? TransactionKind.expense;
    _categoryId = existing?.categoryId;
    _subcategory = existing?.subcategory;
    _occurredAt = existing?.occurredAt ?? DateTime.now();
    _attachments = [...?existing?.attachments];
    _amountController.text = existing?.amount.toString() ?? '';
    _descriptionController.text = existing?.description ?? '';
    if (_selectedCategory == null) {
      final categories = _availableCategories;
      _categoryId = categories.isEmpty ? null : categories.first.id;
    }
    final subcategories = _selectedCategory?.subcategories ?? const <String>[];
    if (!subcategories.contains(_subcategory)) {
      _subcategory = subcategories.isEmpty ? null : subcategories.first;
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
    super.dispose();
  }

  void _changeKind(TransactionKind? kind) {
    if (kind == null) return;
    setState(() {
      _kind = kind;
      final categories = _availableCategories;
      _categoryId = categories.isEmpty ? null : categories.first.id;
      final subcategories =
          _selectedCategory?.subcategories ?? const <String>[];
      _subcategory = subcategories.isEmpty ? null : subcategories.first;
    });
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
    final amount = double.parse(_amountController.text.trim());
    final category = _selectedCategory!;
    final result = FinanceTransaction.create(
      id: widget.existing?.id,
      kind: _kind,
      amount: amount,
      categoryId: category.id,
      subcategory: _subcategory!,
      description: _descriptionController.text.trim(),
      occurredAt: _occurredAt,
      attachments: _attachments,
      isDraft: widget.confirmDraft ? false : widget.existing?.isDraft ?? false,
      loanId: widget.existing?.loanId,
      loanInstallmentIndex: widget.existing?.loanInstallmentIndex,
      scheduledPaymentId: widget.existing?.scheduledPaymentId,
      scheduledPaymentOccurrence: widget.existing?.scheduledPaymentOccurrence,
    );
    _saved = true;
    Navigator.of(context).pop(result);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final categories = _availableCategories;
    final subcategories = _selectedCategory?.subcategories ?? const <String>[];
    final existing = widget.existing != null;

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
            const SizedBox(height: 22),
            TextFormField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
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
            TextFormField(
              key: const ValueKey('transaction-title'),
              controller: _descriptionController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Title',
                hintText: 'What was this transaction for?',
              ),
              validator: (value) =>
                  value?.trim().isEmpty ?? true ? 'Enter a title' : null,
            ),
            const SizedBox(height: 20),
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
            const SizedBox(height: 20),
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
            if (_attachments.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  'Add receipts or other files if you need them.',
                  style: TextStyle(color: Color(0xFF747B76), fontSize: 12),
                ),
              )
            else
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
              onPressed: _busy ? null : _save,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: Text(
                widget.confirmDraft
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
