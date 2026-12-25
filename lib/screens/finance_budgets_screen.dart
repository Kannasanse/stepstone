// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../models/finance_data.dart';
import '../services/finance_budget_service.dart';

class FinanceBudgetsScreen extends StatefulWidget {
  const FinanceBudgetsScreen({
    required this.budgets,
    required this.categories,
    required this.transactions,
    required this.maskAmounts,
    required this.onChanged,
    this.initialBudgetId,
    super.key,
  });

  final List<FinanceBudget> budgets;
  final List<FinanceCategory> categories;
  final List<FinanceTransaction> transactions;
  final bool maskAmounts;
  final Future<bool> Function(List<FinanceBudget>) onChanged;
  final String? initialBudgetId;

  @override
  State<FinanceBudgetsScreen> createState() => _FinanceBudgetsScreenState();
}

class _FinanceBudgetsScreenState extends State<FinanceBudgetsScreen> {
  late List<FinanceBudget> _budgets = [...widget.budgets];
  bool _openedInitialBudget = false;

  String _currency(double amount) => NumberFormat.currency(
        locale: 'en_IN',
        symbol: '₹',
        decimalDigits: 2,
      ).format(amount);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_openedInitialBudget || widget.initialBudgetId == null) return;
    _openedInitialBudget = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final budget = _findBudget(widget.initialBudgetId!);
      if (budget != null && mounted) _openDetail(budget);
    });
  }

  FinanceBudget? _findBudget(String id) {
    for (final budget in _budgets) {
      if (budget.id == id) return budget;
    }
    return null;
  }

  Future<void> _openForm([FinanceBudget? existing]) async {
    final budget = await Navigator.of(context).push<FinanceBudget>(
      MaterialPageRoute(
        builder: (_) => FinanceBudgetFormScreen(
          categories: widget.categories,
          existing: existing,
          maskAmounts: widget.maskAmounts,
        ),
      ),
    );
    if (budget == null) return;
    final next = [..._budgets];
    final index = next.indexWhere((item) => item.id == budget.id);
    if (index < 0) {
      next.add(budget);
    } else {
      next[index] = budget;
    }
    if (await widget.onChanged(next) && mounted) {
      setState(() => _budgets = next);
    }
  }

  Future<void> _deleteBudget(FinanceBudget budget) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete budget?'),
        content: Text(
          '“${budget.name}” will be removed. Transactions remain unchanged.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final next = _budgets.where((item) => item.id != budget.id).toList();
    if (await widget.onChanged(next) && mounted) {
      setState(() => _budgets = next);
    }
  }

  Future<void> _openDetail(FinanceBudget budget) async {
    final transaction = await Navigator.of(context).push<FinanceTransaction>(
      MaterialPageRoute(
        builder: (_) => FinanceBudgetDetailScreen(
          budget: budget,
          transactions: widget.transactions,
          maskAmounts: widget.maskAmounts,
          onEditTransaction: (transaction) =>
              Navigator.of(context).pop(transaction),
        ),
      ),
    );
    if (transaction != null && mounted) {
      Navigator.of(context).pop(transaction);
    }
  }

  FinanceBudgetSummary _summary(FinanceBudget budget) =>
      FinanceBudgetService.summarize(budget, widget.transactions);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Budgets'),
          actions: [
            IconButton(
              tooltip: 'Create budget',
              onPressed: _openForm,
              icon: const Icon(Icons.add_rounded),
            ),
          ],
        ),
        body: _budgets.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.account_balance_wallet_outlined,
                        size: 48,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Create a budget to track spending or savings.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _openForm,
                        icon: const Icon(Icons.add),
                        label: const Text('Create budget'),
                      ),
                    ],
                  ),
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  for (final budget in _budgets)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _BudgetProgressCard(
                        summary: _summary(budget),
                        currency: _currency,
                        maskAmounts: widget.maskAmounts,
                        onTap: () => _openDetail(budget),
                        onEdit: () => _openForm(budget),
                        onDelete: () => _deleteBudget(budget),
                      ),
                    ),
                ],
              ),
        floatingActionButton: _budgets.isEmpty
            ? null
            : FloatingActionButton.extended(
                onPressed: _openForm,
                icon: const Icon(Icons.add),
                label: const Text('New budget'),
              ),
      );
}

class FinanceBudgetOverviewCard extends StatelessWidget {
  const FinanceBudgetOverviewCard({
    required this.budgets,
    required this.transactions,
    required this.maskAmounts,
    required this.onOpen,
    required this.onCreate,
    super.key,
  });

  final List<FinanceBudget> budgets;
  final List<FinanceTransaction> transactions;
  final bool maskAmounts;
  final ValueChanged<FinanceBudget> onOpen;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: 2,
    ).format;
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Budgets',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
                TextButton(
                  onPressed: onCreate,
                  child: Text(budgets.isEmpty ? 'Create' : 'Manage'),
                ),
              ],
            ),
            if (budgets.isEmpty)
              Text(
                'Create an expense or savings budget to track progress here.',
                style: TextStyle(color: colorScheme.onSurfaceVariant),
              )
            else
              for (final budget in budgets)
                Builder(
                  builder: (context) {
                    final summary = FinanceBudgetService.summarize(
                      budget,
                      transactions,
                    );
                    final percent =
                        budget.amount == 0 ? 0 : summary.total / budget.amount;
                    final label = budget.type == FinanceBudgetType.expense
                        ? 'spent'
                        : 'saved';
                    return InkWell(
                      key: ValueKey('dashboard-budget-${budget.id}'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => onOpen(budget),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    budget.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Text(
                                  maskAmounts
                                      ? '${(percent * 100).toStringAsFixed(0)}% ${label == 'spent' ? 'spent' : 'saved'}'
                                      : '${currency(summary.total)} / ${currency(budget.amount)}',
                                ),
                              ],
                            ),
                            const SizedBox(height: 7),
                            LinearProgressIndicator(
                              value: percent.clamp(0.0, 1.0).toDouble(),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${budget.type.label} · ${budget.period.label.toLowerCase()}',
                              style: TextStyle(
                                color: colorScheme.onSurfaceVariant,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
          ],
        ),
      ),
    );
  }
}

class FinanceBudgetDetailScreen extends StatelessWidget {
  const FinanceBudgetDetailScreen({
    required this.budget,
    required this.transactions,
    required this.maskAmounts,
    required this.onEditTransaction,
    super.key,
  });

  final FinanceBudget budget;
  final List<FinanceTransaction> transactions;
  final bool maskAmounts;
  final ValueChanged<FinanceTransaction> onEditTransaction;

  String _currency(double amount) => NumberFormat.currency(
        locale: 'en_IN',
        symbol: '₹',
        decimalDigits: 2,
      ).format(amount);

  @override
  Widget build(BuildContext context) {
    final summary = FinanceBudgetService.summarize(budget, transactions);
    final range = summary.period;
    final periodTransactions = range == null
        ? const <FinanceTransaction>[]
        : transactions
            .where(
              (transaction) =>
                  !transaction.isDraft &&
                  transaction.kind == budget.type.transactionKind &&
                  range.contains(transaction.occurredAt),
            )
            .toList();
    final totalByKind = periodTransactions.fold<double>(
      0,
      (total, transaction) => total + transaction.amount,
    );
    final percent = budget.amount == 0 ? 0 : summary.total / budget.amount;
    final startLabel = range == null ? 'Not started' : _dateLabel(range.start);
    final endLabel = range == null
        ? ''
        : _dateLabel(range.end.subtract(const Duration(days: 1)));

    return Scaffold(
      appBar: AppBar(title: Text(budget.name)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${budget.type.label} · ${budget.period.label} budget'),
                  const SizedBox(height: 5),
                  Text('$startLabel – $endLabel'),
                  const SizedBox(height: 14),
                  Text(
                    maskAmounts
                        ? '${(percent * 100).toStringAsFixed(1)}% ${budget.type == FinanceBudgetType.expense ? 'spent' : 'saved'}'
                        : '${_currency(summary.total)} of ${_currency(budget.amount)}',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 10),
                  LinearProgressIndicator(
                    value: percent.clamp(0.0, 1.0).toDouble(),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${(percent * 100).toStringAsFixed(1)}% of budget',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Transactions · ${summary.transactions.length}',
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          if (summary.transactions.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(18),
                child: Text('No transactions in this budget period yet.'),
              ),
            )
          else
            for (final transaction in summary.transactions)
              Card(
                child: ListTile(
                  key: ValueKey('budget-transaction-${transaction.id}'),
                  onTap: () => onEditTransaction(transaction),
                  title: Text(
                    transaction.description.isEmpty
                        ? transaction.subcategory
                        : transaction.description,
                  ),
                  subtitle: Text(
                    '${transaction.subcategory} · ${_dateLabel(transaction.occurredAt)}'
                    '${transaction.notes.isEmpty ? '' : '\n${transaction.notes}'}',
                  ),
                  isThreeLine: transaction.notes.isNotEmpty,
                  trailing: Text(
                    maskAmounts
                        ? totalByKind == 0
                            ? '0%'
                            : '${(transaction.amount / totalByKind * 100).toStringAsFixed(1)}%'
                        : _currency(transaction.amount),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class FinanceBudgetFormScreen extends StatefulWidget {
  const FinanceBudgetFormScreen({
    required this.categories,
    this.maskAmounts = false,
    this.existing,
    super.key,
  });

  final List<FinanceCategory> categories;
  final bool maskAmounts;
  final FinanceBudget? existing;

  @override
  State<FinanceBudgetFormScreen> createState() =>
      _FinanceBudgetFormScreenState();
}

class _FinanceBudgetFormScreenState extends State<FinanceBudgetFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _amountController = TextEditingController();
  late FinanceBudgetType _type;
  late FinanceBudgetPeriod _period;
  late DateTime _startDate;
  final Set<String> _includedCategoryIds = {};
  final Set<String> _excludedCategoryIds = {};

  List<FinanceCategory> get _categories => widget.categories
      .where((category) => category.kind == _type.transactionKind)
      .toList();

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _type = existing?.type ?? FinanceBudgetType.expense;
    _period = existing?.period ?? FinanceBudgetPeriod.month;
    _startDate = existing?.startDate ?? DateTime.now();
    _nameController.text = existing?.name ?? '';
    _amountController.text = existing?.amount.toString() ?? '';
    _includedCategoryIds.addAll(existing?.includedCategoryIds ?? const []);
    _excludedCategoryIds.addAll(existing?.excludedCategoryIds ?? const []);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _chooseStartDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (selected != null) setState(() => _startDate = selected);
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final included = _includedCategoryIds.toSet();
    final excluded =
        _excludedCategoryIds.where((id) => !included.contains(id)).toSet();
    Navigator.of(context).pop(
      FinanceBudget(
        id: widget.existing?.id ?? const Uuid().v4(),
        name: _nameController.text,
        amount: double.parse(_amountController.text.trim()),
        type: _type,
        period: _period,
        startDate: _startDate,
        includedCategoryIds: included.toList(),
        excludedCategoryIds: excluded.toList(),
      ),
    );
  }

  Widget _categoryChips({
    required List<FinanceCategory> categories,
    required Set<String> selected,
    required ValueChanged<String> toggle,
  }) =>
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final category in categories)
            FilterChip(
              label: Text(category.name),
              selected: selected.contains(category.id),
              onSelected: (_) => toggle(category.id),
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final excludedOptions = _categories
        .where((category) => !_includedCategoryIds.contains(category.id))
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'New budget' : 'Edit budget'),
        actions: [
          TextButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            SegmentedButton<FinanceBudgetType>(
              segments: const [
                ButtonSegment(
                  value: FinanceBudgetType.expense,
                  label: Text('Expense'),
                  icon: Icon(Icons.north_east_rounded),
                ),
                ButtonSegment(
                  value: FinanceBudgetType.savings,
                  label: Text('Savings'),
                  icon: Icon(Icons.savings_outlined),
                ),
              ],
              selected: {_type},
              onSelectionChanged: (selection) => setState(() {
                _type = selection.first;
                final availableIds =
                    _categories.map((category) => category.id).toSet();
                _includedCategoryIds.removeWhere(
                  (id) => !availableIds.contains(id),
                );
                _excludedCategoryIds.removeWhere(
                  (id) => !availableIds.contains(id),
                );
              }),
            ),
            const SizedBox(height: 18),
            TextFormField(
              key: const ValueKey('budget-name'),
              controller: _nameController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Budget name'),
              validator: (value) =>
                  value?.trim().isEmpty ?? true ? 'Enter a name' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              key: const ValueKey('budget-amount'),
              controller: _amountController,
              obscureText: widget.maskAmounts,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Budget amount',
                prefixText: '₹ ',
              ),
              validator: (value) {
                final amount = double.tryParse(value?.trim() ?? '');
                return amount == null || !amount.isFinite || amount <= 0
                    ? 'Enter an amount greater than zero'
                    : null;
              },
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<FinanceBudgetPeriod>(
              initialValue: _period,
              decoration: const InputDecoration(labelText: 'Budget period'),
              items: FinanceBudgetPeriod.values
                  .map(
                    (period) => DropdownMenuItem(
                      value: period,
                      child: Text(period.label),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) setState(() => _period = value);
              },
            ),
            const SizedBox(height: 14),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Starting from'),
              subtitle: Text(DateFormat('d MMMM yyyy').format(_startDate)),
              trailing: const Icon(Icons.calendar_month_outlined),
              onTap: _chooseStartDate,
            ),
            const SizedBox(height: 12),
            Text(
              'Include categories',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            const Text(
              'Select categories to restrict the budget. Leave empty to include all.',
            ),
            const SizedBox(height: 8),
            _categoryChips(
              categories: _categories,
              selected: _includedCategoryIds,
              toggle: (id) => setState(() {
                if (!_includedCategoryIds.add(id)) {
                  _includedCategoryIds.remove(id);
                } else {
                  _excludedCategoryIds.remove(id);
                }
              }),
            ),
            const SizedBox(height: 16),
            Text(
              'Exclude categories',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            const Text(
              'Choose from categories not selected above. Exclusions apply when Include is left empty.',
            ),
            const SizedBox(height: 8),
            _categoryChips(
              categories: excludedOptions,
              selected: _excludedCategoryIds,
              toggle: (id) => setState(() {
                if (!_excludedCategoryIds.add(id)) {
                  _excludedCategoryIds.remove(id);
                }
              }),
            ),
            const SizedBox(height: 22),
            FilledButton(onPressed: _save, child: const Text('Save budget')),
          ],
        ),
      ),
    );
  }
}

class _BudgetProgressCard extends StatelessWidget {
  const _BudgetProgressCard({
    required this.summary,
    required this.currency,
    required this.maskAmounts,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  final FinanceBudgetSummary summary;
  final String Function(double) currency;
  final bool maskAmounts;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final budget = summary.budget;
    final ratio = summary.total / budget.amount;
    final label = budget.type == FinanceBudgetType.expense ? 'spent' : 'saved';
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      budget.name,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  PopupMenuButton<String>(
                    onSelected: (value) {
                      if (value == 'edit') onEdit();
                      if (value == 'delete') onDelete();
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(value: 'edit', child: Text('Edit')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
                ],
              ),
              Text(
                '${budget.type.label} · ${budget.period.label.toLowerCase()} · starts ${DateFormat('d MMM yyyy').format(budget.startDate)}',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      maskAmounts
                          ? '${(ratio * 100).toStringAsFixed(1)}% $label'
                          : '${currency(summary.total)} $label of ${currency(budget.amount)}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text('${summary.transactions.length} transactions'),
                ],
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(value: ratio.clamp(0.0, 1.0)),
            ],
          ),
        ),
      ),
    );
  }
}

String _dateLabel(DateTime date) => DateFormat('d MMM yyyy').format(date);
