// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/finance_data.dart';
import '../screens/gemini_chat_screen.dart';
import '../services/gemini_ai_service.dart';
import '../widgets/ai_response_content.dart';

class SpendAnalyserScreen extends StatefulWidget {
  const SpendAnalyserScreen({
    required this.data,
    required this.service,
    this.maskAmounts = false,
    super.key,
  });

  final FinanceData data;
  final GeminiAiService service;
  final bool maskAmounts;

  @override
  State<SpendAnalyserScreen> createState() => _SpendAnalyserScreenState();
}

class _SpendAnalyserScreenState extends State<SpendAnalyserScreen> {
  GeminiSpendAnalysis? _analysis;
  String? _errorMessage;
  bool _analysing = false;

  NumberFormat get _currency => NumberFormat.currency(
        locale: 'en_IN',
        symbol: '₹',
        decimalDigits: 2,
      );

  String _amount(double value, double total) => widget.maskAmounts
      ? '${(total <= 0 ? 0 : value / total * 100).toStringAsFixed(1)}% of total'
      : _currency.format(value);

  Future<void> _analyse() async {
    setState(() {
      _analysing = true;
      _errorMessage = null;
    });
    try {
      final analysis = await widget.service.analyzeSpending(widget.data);
      if (mounted) setState(() => _analysis = analysis);
    } on GeminiAiException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage =
              'Could not reach Gemini. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _analysing = false);
    }
  }

  void _askMore() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => GeminiChatScreen(
          data: widget.data,
          service: widget.service,
          maskAmounts: widget.maskAmounts,
        ),
      ),
    );
  }

  Widget _metric({
    required BuildContext context,
    required String label,
    required String value,
    required IconData icon,
  }) =>
      Container(
        constraints: const BoxConstraints(minHeight: 92),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Icon(
              icon,
              size: 19,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 8),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      );

  Widget _overviewCard(
    BuildContext context,
    GeminiSpendAnalysis analysis,
  ) {
    final monthlyTotals = analysis.summary.monthAmounts.values
        .map((groups) => groups.values.fold<double>(0, (a, b) => a + b))
        .toList();
    final total = monthlyTotals.fold<double>(0, (a, b) => a + b);
    final activeMonths = monthlyTotals.where((amount) => amount > 0).length;
    final average = activeMonths == 0 ? 0.0 : total / activeMonths;

    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Your 12-month overview',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final width = (constraints.maxWidth - 10) / 2;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    SizedBox(
                      width: width,
                      child: _metric(
                        context: context,
                        label: 'Total spent',
                        value: _amount(total, total),
                        icon: Icons.account_balance_wallet_outlined,
                      ),
                    ),
                    SizedBox(
                      width: width,
                      child: _metric(
                        context: context,
                        label: 'Active months',
                        value: '$activeMonths of 12',
                        icon: Icons.calendar_month_outlined,
                      ),
                    ),
                    SizedBox(
                      width: width,
                      child: _metric(
                        context: context,
                        label: 'Avg. per active month',
                        value: _amount(average, total),
                        icon: Icons.trending_up_rounded,
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _categoryCard(BuildContext context, GeminiSpendAnalysis analysis) {
    final totals = <String, double>{};
    for (final entry in analysis.summary.localCategoryLabels.entries) {
      totals[entry.value] = analysis.summary.monthAmounts.values.fold<double>(
        0,
        (total, amounts) => total + (amounts[entry.key] ?? 0),
      );
    }
    final categories = totals.entries.where((entry) => entry.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (categories.isEmpty) return const SizedBox.shrink();
    final maximum = categories.first.value;
    final total = categories.fold<double>(0, (sum, item) => sum + item.value);

    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Spending by category',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 8),
            for (final category in categories)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            category.key,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        Text(
                          widget.maskAmounts
                              ? '${(category.value / total * 100).toStringAsFixed(1)}%'
                              : _currency.format(category.value),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        minHeight: 7,
                        value: widget.maskAmounts
                            ? category.value / total
                            : category.value / maximum,
                        backgroundColor:
                            Theme.of(context).colorScheme.surfaceContainerHigh,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Spend analyser')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Card(
              color: Theme.of(context).colorScheme.secondaryContainer,
              elevation: 0,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.lock_outline_rounded,
                      color: Theme.of(context).colorScheme.onSecondaryContainer,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'When you tap Analyze spending, Talli sends Gemini only monthly totals and anonymous groups for built-in everyday expenses. Names, titles, exact dates, attachments, income, loans, investments, and custom categories stay out of the request.',
                        style: TextStyle(
                          color: Theme.of(context)
                              .colorScheme
                              .onSecondaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const ValueKey('analyze-spending'),
              onPressed: _analysing ? null : _analyse,
              icon: _analysing
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_awesome_rounded),
              label: Text(
                _analysing ? 'Analyzing…' : 'Analyze spending',
              ),
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: 16),
              Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    _errorMessage!,
                    key: const ValueKey('spend-analysis-error'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ),
            ],
            if (_analysis case final analysis?) ...[
              const SizedBox(height: 20),
              _overviewCard(context, analysis),
              const SizedBox(height: 12),
              _categoryCard(context, analysis),
              const SizedBox(height: 12),
              Card(
                elevation: 0,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Insights and trends',
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                      ),
                      AiResponseContent(
                        key: const ValueKey('spend-analysis-result'),
                        text: widget.maskAmounts
                            ? 'AI narrative is hidden while amount masking is enabled because it may contain exact financial values.'
                            : analysis.text,
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const ValueKey('open-spending-chat'),
              onPressed: _askMore,
              icon: const Icon(Icons.chat_bubble_outline_rounded),
              label: const Text('Ask more'),
            ),
          ],
        ),
      );
}
