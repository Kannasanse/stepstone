import 'dart:convert';

import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../models/finance_data.dart';
import '../services/finance_category_csv_importer.dart';
import '../widgets/category_icon_pack.dart';

class CategoryManagerScreen extends StatefulWidget {
  const CategoryManagerScreen({
    required this.categories,
    required this.onChanged,
    super.key,
  });

  final List<FinanceCategory> categories;
  final ValueChanged<List<FinanceCategory>> onChanged;

  @override
  State<CategoryManagerScreen> createState() => _CategoryManagerScreenState();
}

class _CategoryManagerScreenState extends State<CategoryManagerScreen> {
  late List<FinanceCategory> _categories = [...widget.categories];
  TransactionKind _kind = TransactionKind.expense;
  bool _importing = false;

  List<FinanceCategory> get _visibleCategories =>
      _categories.where((category) => category.kind == _kind).toList();

  void _updateCategory(FinanceCategory updated) {
    final categories = _categories
        .map((category) => category.id == updated.id ? updated : category)
        .toList();
    setState(() => _categories = categories);
    widget.onChanged(categories);
  }

  Future<void> _addCategory() async {
    final result = await showDialog<
        ({
          String name,
          String subcategory,
          String categoryIconKey,
          String subcategoryIconKey,
        })>(
      context: context,
      builder: (context) => const _AddCategoryDialog(),
    );
    if (result == null || !mounted) return;
    final duplicate = _visibleCategories.any(
      (category) => category.name.toLowerCase() == result.name.toLowerCase(),
    );
    if (duplicate) {
      _message(
        'A ${_kind.label.toLowerCase()} category with that name exists.',
      );
      return;
    }

    final categories = [
      ..._categories,
      FinanceCategory(
        id: const Uuid().v4(),
        name: result.name,
        kind: _kind,
        subcategories: [result.subcategory],
        iconKey: result.categoryIconKey,
        subcategoryIconKeys: {
          result.subcategory: result.subcategoryIconKey,
        },
        isCustom: true,
      ),
    ];
    setState(() => _categories = categories);
    widget.onChanged(categories);
  }

  Future<void> _addSubcategory(FinanceCategory category) async {
    final result = await showDialog<({String name, String iconKey})>(
      context: context,
      builder: (context) => const _AddSubcategoryDialog(),
    );
    if (result == null || !mounted) return;
    if (category.subcategories.any(
      (item) => item.toLowerCase() == result.name.toLowerCase(),
    )) {
      _message('That subcategory already exists.');
      return;
    }
    _updateCategory(
      category.withSubcategory(result.name, iconKey: result.iconKey),
    );
  }

  Future<void> _importCsv() async {
    if (_importing) return;
    setState(() => _importing = true);
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['csv'],
        withData: true,
      );
      if (picked == null) return;
      final bytes = picked.files.single.bytes;
      if (bytes == null) {
        throw const FormatException('The selected CSV could not be read.');
      }
      final result = FinanceCategoryCsvImporter.importCategories(
        csv: utf8.decode(bytes),
        existingCategories: _categories,
        newCategoryKind: _kind,
      );
      if (!mounted) return;
      setState(() => _categories = result.categories);
      widget.onChanged(result.categories);
      if (result.addedCategories == 0 && result.addedSubcategories == 0) {
        _message(
          'No new categories or subcategories were added. '
          '${result.ignoredDuplicates} duplicate rows were skipped.',
        );
      } else {
        _message(
          'Added ${result.addedCategories} categories and '
          '${result.addedSubcategories} subcategories; '
          'skipped ${result.ignoredDuplicates} duplicates.',
        );
      }
    } catch (error) {
      if (mounted) _message('Could not import categories: $error');
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  void _message(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Categories'),
          actions: [
            IconButton(
              tooltip: 'Import categories CSV',
              onPressed: _importing ? null : _importCsv,
              icon: _importing
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.upload_file_outlined),
            ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 8),
              child: Text(
                'Import a CSV with Category and Subcategory columns. '
                'New categories use the selected ${_kind.label.toLowerCase()} '
                'type; matching categories keep their existing type.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
              child: SegmentedButton<TransactionKind>(
                segments: const [
                  ButtonSegment(
                    value: TransactionKind.expense,
                    label: Text('Expenses'),
                  ),
                  ButtonSegment(
                    value: TransactionKind.income,
                    label: Text('Income'),
                  ),
                ],
                selected: {_kind},
                onSelectionChanged: (selection) =>
                    setState(() => _kind = selection.first),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                children: [
                  ..._visibleCategories.map(
                    (category) => _CategoryCard(
                      category: category,
                      onAddSubcategory: () => _addSubcategory(category),
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _addCategory,
                    icon: const Icon(Icons.add),
                    label: const Text('Create category'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.category, required this.onAddSubcategory});

  final FinanceCategory category;
  final VoidCallback onAddSubcategory;

  @override
  Widget build(BuildContext context) => Card(
        color: Theme.of(context).colorScheme.surface,
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CategoryIconView(
                    iconKey: category.iconKey,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      category.name,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  if (category.isCustom)
                    const Chip(
                      label: Text('Custom'),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                    ),
                  IconButton(
                    tooltip: 'Add subcategory',
                    onPressed: onAddSubcategory,
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                runSpacing: 0,
                children: category.subcategories
                    .map(
                      (subcategory) => Chip(
                        avatar: CategoryIconView(
                          iconKey: category.iconKeyForSubcategory(subcategory),
                          size: 16,
                        ),
                        label: Text(subcategory),
                        visualDensity: VisualDensity.compact,
                        backgroundColor:
                            Theme.of(context).colorScheme.surfaceContainerLow,
                        side: BorderSide.none,
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
        ),
      );
}

class _AddCategoryDialog extends StatefulWidget {
  const _AddCategoryDialog();

  @override
  State<_AddCategoryDialog> createState() => _AddCategoryDialogState();
}

class _AddCategoryDialogState extends State<_AddCategoryDialog> {
  final _nameController = TextEditingController();
  final _subcategoryController = TextEditingController();
  String _categoryIconKey = 'category';
  String _subcategoryIconKey = 'receipt';

  @override
  void dispose() {
    _nameController.dispose();
    _subcategoryController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();
    final subcategory = _subcategoryController.text.trim();
    if (name.isEmpty || subcategory.isEmpty) return;
    Navigator.pop(
      context,
      (
        name: name,
        subcategory: subcategory,
        categoryIconKey: _categoryIconKey,
        subcategoryIconKey: _subcategoryIconKey,
      ),
    );
  }

  Future<void> _chooseCategoryIcon() async {
    final key = await showCategoryIconPicker(
      context,
      selectedKey: _categoryIconKey,
    );
    if (key != null && mounted) setState(() => _categoryIconKey = key);
  }

  Future<void> _chooseSubcategoryIcon() async {
    final key = await showCategoryIconPicker(
      context,
      selectedKey: _subcategoryIconKey,
    );
    if (key != null && mounted) setState(() => _subcategoryIconKey = key);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Create category'),
        content: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .42,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: _nameController,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: 'Category name',
                    suffixIcon: IconButton(
                      tooltip: 'Choose category icon',
                      onPressed: _chooseCategoryIcon,
                      icon: CategoryIconView(iconKey: _categoryIconKey),
                    ),
                  ),
                ),
                TextField(
                  controller: _subcategoryController,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: 'First subcategory',
                    suffixIcon: IconButton(
                      tooltip: 'Choose subcategory icon',
                      onPressed: _chooseSubcategoryIcon,
                      icon: CategoryIconView(iconKey: _subcategoryIconKey),
                    ),
                  ),
                  onSubmitted: (_) => _submit(),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(onPressed: _submit, child: const Text('Create')),
        ],
      );
}

class _AddSubcategoryDialog extends StatefulWidget {
  const _AddSubcategoryDialog();

  @override
  State<_AddSubcategoryDialog> createState() => _AddSubcategoryDialogState();
}

class _AddSubcategoryDialogState extends State<_AddSubcategoryDialog> {
  final _controller = TextEditingController();
  String _iconKey = 'receipt';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isNotEmpty) {
      Navigator.pop(context, (name: name, iconKey: _iconKey));
    }
  }

  Future<void> _chooseIcon() async {
    final key = await showCategoryIconPicker(context, selectedKey: _iconKey);
    if (key != null && mounted) setState(() => _iconKey = key);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Add subcategory'),
        content: TextField(
          controller: _controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Subcategory name'),
          onSubmitted: (_) => _submit(),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        actions: [
          Align(
            alignment: Alignment.centerLeft,
            child: _IconChoiceTile(
              label: 'Subcategory icon',
              iconKey: _iconKey,
              onTap: _chooseIcon,
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: _submit, child: const Text('Add')),
            ],
          ),
        ],
      );
}

class _IconChoiceTile extends StatelessWidget {
  const _IconChoiceTile({
    required this.label,
    required this.iconKey,
    required this.onTap,
  });

  final String label;
  final String iconKey;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: CategoryIconView(iconKey: iconKey),
        title: Text(label),
        subtitle: Text(categoryIconLabel(iconKey)),
        trailing: const Icon(Icons.edit_outlined, size: 18),
        onTap: onTap,
      );
}
