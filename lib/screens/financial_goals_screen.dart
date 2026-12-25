// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../models/finance_data.dart';
import '../services/gemini_ai_service.dart';
import '../widgets/ai_response_content.dart';

class FinancialGoalsScreen extends StatefulWidget {
  const FinancialGoalsScreen({
    required this.goals,
    required this.data,
    required this.service,
    required this.onChanged,
    this.maskAmounts = false,
    super.key,
  });

  final List<FinancialGoal> goals;
  final FinanceData data;
  final GeminiAiService service;
  final Future<bool> Function(List<FinancialGoal>) onChanged;
  final bool maskAmounts;

  @override
  State<FinancialGoalsScreen> createState() => _FinancialGoalsScreenState();
}

class _FinancialGoalsScreenState extends State<FinancialGoalsScreen> {
  late List<FinancialGoal> _goals = [...widget.goals];
  final Set<String> _planningGoalIds = {};

  NumberFormat get _currency => NumberFormat.currency(
        locale: 'en_IN',
        symbol: '₹',
        decimalDigits: 0,
      );

  Future<void> _openForm([FinancialGoal? existing]) async {
    final goal = await Navigator.of(context).push<FinancialGoal>(
      MaterialPageRoute(
        builder: (_) => FinancialGoalFormScreen(
          existing: existing,
          maskAmounts: widget.maskAmounts,
        ),
      ),
    );
    if (goal == null) return;
    final next = [..._goals];
    final index = next.indexWhere((item) => item.id == goal.id);
    if (index < 0) {
      next.add(goal);
    } else {
      next[index] = goal;
    }
    if (await widget.onChanged(next) && mounted) {
      setState(() => _goals = next);
    }
  }

  Future<void> _addContribution(FinancialGoal goal) async {
    final formKey = GlobalKey<FormState>();
    var amountText = '';
    final amount = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Add to ${goal.name}'),
        content: Form(
          key: formKey,
          child: TextFormField(
            autofocus: true,
            obscureText: widget.maskAmounts,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (value) => amountText = value,
            decoration: const InputDecoration(
              labelText: 'Amount saved',
              prefixText: '₹ ',
            ),
            validator: (value) {
              final parsed = double.tryParse(value?.trim() ?? '');
              if (parsed == null || !parsed.isFinite || parsed <= 0) {
                return 'Enter an amount greater than zero.';
              }
              return null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              Navigator.pop(
                context,
                double.parse(amountText.trim()),
              );
            },
            child: const Text('Save contribution'),
          ),
        ],
      ),
    );
    if (amount == null || !mounted) return;
    final updated = goal.withContribution(
      FinancialGoalContribution(
        id: const Uuid().v4(),
        amount: amount,
        date: DateTime.now(),
      ),
    );
    await _replaceGoal(updated);
  }

  Future<void> _generatePlan(FinancialGoal goal) async {
    setState(() => _planningGoalIds.add(goal.id));
    try {
      final plan = await widget.service.createGoalPlan(
        data: widget.data,
        goal: goal,
      );
      if (mounted) await _replaceGoal(goal.withPlan(plan.text));
    } on GeminiAiException catch (error) {
      if (mounted) _showMessage(error.message);
    } catch (error) {
      if (mounted) _showMessage('Could not create a goal plan: $error');
    } finally {
      if (mounted) setState(() => _planningGoalIds.remove(goal.id));
    }
  }

  Future<void> _replaceGoal(FinancialGoal updated) async {
    final next =
        _goals.map((goal) => goal.id == updated.id ? updated : goal).toList();
    if (await widget.onChanged(next) && mounted) {
      setState(() => _goals = next);
    }
  }

  Future<void> _deleteGoal(FinancialGoal goal) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this goal?'),
        content: Text(
            '“${goal.name}” and its contribution history will be removed.'),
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
    final next = _goals.where((item) => item.id != goal.id).toList();
    if (await widget.onChanged(next) && mounted) {
      setState(() => _goals = next);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _goalCard(FinancialGoal goal) {
    final colors = Theme.of(context).colorScheme;
    final linkedTransactions = widget.data.transactions
        .where(
          (transaction) =>
              transaction.financialGoalId == goal.id && !transaction.isDraft,
        )
        .toList();
    final savedAmount = goal.savedAmount +
        linkedTransactions.fold<double>(
          0,
          (total, transaction) => total + transaction.amount,
        );
    final progress =
        (savedAmount / goal.targetAmount).clamp(0.0, 1.0).toDouble();
    final remaining =
        (goal.targetAmount - savedAmount).clamp(0.0, double.infinity);
    return Card(
      key: ValueKey('financial-goal-${goal.id}'),
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        goal.name,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${goal.type.label} · ${goal.option}',
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Goal options',
                  onSelected: (value) {
                    if (value == 'edit') _openForm(goal);
                    if (value == 'delete') _deleteGoal(goal);
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit goal')),
                    PopupMenuItem(value: 'delete', child: Text('Delete goal')),
                  ],
                ),
              ],
            ),
            if (goal.description.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                goal.description,
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text(
                    widget.maskAmounts
                        ? '${(progress * 100).round()}% saved'
                        : '${_currency.format(savedAmount)} saved',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  '${(progress * 100).round()}%',
                  style: TextStyle(
                    color: colors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              borderRadius: BorderRadius.circular(8),
            ),
            const SizedBox(height: 7),
            Text(
              widget.maskAmounts
                  ? remaining <= 0
                      ? 'Goal reached'
                      : '${((remaining / goal.targetAmount) * 100).round()}% remaining'
                  : remaining <= 0
                      ? 'Goal reached · target ${_currency.format(goal.targetAmount)}'
                      : '${_currency.format(remaining)} to go of ${_currency.format(goal.targetAmount)}',
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 3),
            Text(
              'Target ${DateFormat.yMMMd().format(goal.targetDate)} · '
              '${goal.contributions.length + linkedTransactions.length} contributions',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: ValueKey('add-goal-contribution-${goal.id}'),
                  onPressed: () => _addContribution(goal),
                  icon: const Icon(Icons.savings_outlined),
                  label: const Text('Add savings'),
                ),
                FilledButton.tonalIcon(
                  key: ValueKey('generate-goal-plan-${goal.id}'),
                  onPressed: _planningGoalIds.contains(goal.id)
                      ? null
                      : () => _generatePlan(goal),
                  icon: _planningGoalIds.contains(goal.id)
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.auto_awesome_outlined),
                  label: Text(
                    _planningGoalIds.contains(goal.id)
                        ? 'Planning…'
                        : goal.aiPlan == null
                            ? 'Create AI plan'
                            : 'Refresh AI plan',
                  ),
                ),
              ],
            ),
            if (goal.aiPlan case final plan?) ...[
              const SizedBox(height: 14),
              Divider(color: colors.outlineVariant),
              Text(
                'Your plan',
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              AiResponseContent(
                text: widget.maskAmounts
                    ? 'AI plan is hidden while amount masking is enabled because it may contain exact financial values.'
                    : plan,
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Financial goals')),
        body: _goals.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.flag_outlined,
                        size: 48,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Plan for what matters to you',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Create a goal, add savings as you go, and track your progress.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        key: const ValueKey('create-financial-goal'),
                        onPressed: _openForm,
                        icon: const Icon(Icons.add),
                        label: const Text('Create a goal'),
                      ),
                    ],
                  ),
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                children: [
                  Card(
                    elevation: 0,
                    color: Theme.of(context).colorScheme.secondaryContainer,
                    child: const Padding(
                      padding: EdgeInsets.all(14),
                      child: Text(
                        'Goals and savings progress stay on this device. When you request an AI plan, Gemini receives the goal details after common personal identifiers are masked. No transactions or investment records are sent.',
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (final goal in _goals) ...[
                    _goalCard(goal),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
        floatingActionButton: FloatingActionButton.extended(
          key: const ValueKey('create-financial-goal'),
          onPressed: _openForm,
          icon: const Icon(Icons.add),
          label: const Text('New goal'),
        ),
      );
}

class FinancialGoalFormScreen extends StatefulWidget {
  const FinancialGoalFormScreen({
    this.existing,
    this.maskAmounts = false,
    super.key,
  });

  final FinancialGoal? existing;
  final bool maskAmounts;

  @override
  State<FinancialGoalFormScreen> createState() =>
      _FinancialGoalFormScreenState();
}

class _FinancialGoalFormScreenState extends State<FinancialGoalFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _nameController =
      TextEditingController(text: widget.existing?.name ?? '');
  late final _optionController =
      TextEditingController(text: widget.existing?.option ?? '');
  late final _amountController = TextEditingController(
    text: widget.existing?.targetAmount.toStringAsFixed(2) ?? '',
  );
  late final _descriptionController =
      TextEditingController(text: widget.existing?.description ?? '');
  late final _durationController =
      TextEditingController(text: widget.existing?.duration.toString() ?? '');
  late FinancialGoalType _type =
      widget.existing?.type ?? FinancialGoalType.home;
  late GoalDurationUnit _unit =
      widget.existing?.durationUnit ?? GoalDurationUnit.months;
  late String _selectedOption = widget.existing?.option ??
      (_type.options.isEmpty ? '' : _type.options.first);

  @override
  void dispose() {
    _nameController.dispose();
    _optionController.dispose();
    _amountController.dispose();
    _descriptionController.dispose();
    _durationController.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final option = _type == FinancialGoalType.custom
        ? _optionController.text
        : _selectedOption;
    try {
      Navigator.of(context).pop(
        FinancialGoal(
          id: widget.existing?.id ?? const Uuid().v4(),
          name: _nameController.text,
          type: _type,
          option: option,
          targetAmount: double.parse(_amountController.text.trim()),
          description: _descriptionController.text,
          duration: int.parse(_durationController.text.trim()),
          durationUnit: _unit,
          startDate: widget.existing?.startDate ?? DateTime.now(),
          contributions: widget.existing?.contributions ?? const [],
          aiPlan: widget.existing?.aiPlan,
        ),
      );
    } on FormatException {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Check the goal details and try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final options = _type.options;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'Create a goal' : 'Edit goal'),
        actions: [
          TextButton(
            onPressed: _save,
            child: const Text('Save'),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextFormField(
              key: const ValueKey('goal-name'),
              controller: _nameController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Goal name'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Enter a name.'
                  : null,
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<FinancialGoalType>(
              key: const ValueKey('goal-type'),
              initialValue: _type,
              decoration: const InputDecoration(labelText: 'Goal type'),
              items: [
                for (final type in FinancialGoalType.values)
                  DropdownMenuItem(value: type, child: Text(type.label)),
              ],
              onChanged: (type) {
                if (type == null) return;
                setState(() {
                  _type = type;
                  _selectedOption = type.options.firstOrNull ?? '';
                  _optionController.clear();
                });
              },
            ),
            const SizedBox(height: 14),
            if (_type == FinancialGoalType.custom)
              TextFormField(
                key: const ValueKey('goal-option-custom'),
                controller: _optionController,
                decoration: const InputDecoration(
                  labelText: 'What are you saving for?',
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Describe what this goal is for.'
                    : null,
              )
            else
              DropdownButtonFormField<String>(
                key: const ValueKey('goal-option'),
                initialValue:
                    options.contains(_selectedOption) ? _selectedOption : null,
                decoration: const InputDecoration(labelText: 'Goal detail'),
                items: [
                  for (final option in options)
                    DropdownMenuItem(value: option, child: Text(option)),
                ],
                onChanged: (option) {
                  if (option != null) setState(() => _selectedOption = option);
                },
              ),
            const SizedBox(height: 14),
            TextFormField(
              key: const ValueKey('goal-amount'),
              controller: _amountController,
              obscureText: widget.maskAmounts,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Amount needed',
                prefixText: '₹ ',
              ),
              validator: (value) {
                final amount = double.tryParse(value?.trim() ?? '');
                if (amount == null || !amount.isFinite || amount <= 0) {
                  return 'Enter an amount greater than zero.';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              key: const ValueKey('goal-description'),
              controller: _descriptionController,
              textCapitalization: TextCapitalization.sentences,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    key: const ValueKey('goal-duration'),
                    controller: _durationController,
                    keyboardType: TextInputType.number,
                    decoration:
                        const InputDecoration(labelText: 'Target duration'),
                    validator: (value) {
                      final duration = int.tryParse(value?.trim() ?? '');
                      if (duration == null || duration <= 0) {
                        return 'Enter a duration.';
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<GoalDurationUnit>(
                    key: const ValueKey('goal-duration-unit'),
                    initialValue: _unit,
                    decoration: const InputDecoration(labelText: 'Unit'),
                    items: [
                      for (final unit in GoalDurationUnit.values)
                        DropdownMenuItem(
                          value: unit,
                          child: Text(unit.label),
                        ),
                    ],
                    onChanged: (unit) {
                      if (unit != null) setState(() => _unit = unit);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              key: const ValueKey('save-financial-goal'),
              onPressed: _save,
              icon: const Icon(Icons.flag_outlined),
              label: const Text('Save goal'),
            ),
          ],
        ),
      ),
    );
  }
}
