import '../models/finance_data.dart';

class FinanceBudgetSummary {
  const FinanceBudgetSummary({
    required this.budget,
    required this.period,
    required this.transactions,
  });

  final FinanceBudget budget;
  final BudgetPeriodRange? period;
  final List<FinanceTransaction> transactions;

  double get total => transactions.fold<double>(
        0,
        (sum, transaction) => sum + transaction.amount,
      );

  double get progress => (total / budget.amount).clamp(0.0, 1.0).toDouble();
}

class FinanceBudgetService {
  const FinanceBudgetService._();

  static FinanceBudgetSummary summarize(
    FinanceBudget budget,
    Iterable<FinanceTransaction> transactions, {
    DateTime? asOf,
  }) {
    final range = budget.currentRange(asOf);
    if (range == null) {
      return FinanceBudgetSummary(
        budget: budget,
        period: null,
        transactions: const [],
      );
    }
    final matches = transactions
        .where(
          (transaction) =>
              range.contains(transaction.occurredAt) &&
              budget.matchesTransaction(
                transaction,
                manuallyLinked: transaction.manualBudgetIds.contains(budget.id),
              ),
        )
        .toList()
      ..sort((first, second) => second.occurredAt.compareTo(first.occurredAt));
    return FinanceBudgetSummary(
      budget: budget,
      period: range,
      transactions: List.unmodifiable(matches),
    );
  }

  static bool matches(
    FinanceBudget budget,
    FinanceTransaction transaction,
  ) =>
      budget.matchesTransaction(
        transaction,
        manuallyLinked: transaction.manualBudgetIds.contains(budget.id),
      );
}
