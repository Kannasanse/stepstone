import '../models/finance_data.dart';
import 'loan_amortization.dart';

class LoanService {
  const LoanService._();

  static FinanceData generateDueDrafts(FinanceData data, DateTime now) {
    if (data.loans.isEmpty) return data;

    final existingInstallments = {
      for (final transaction in data.transactions)
        if (transaction.loanId != null &&
            transaction.loanInstallmentIndex != null)
          '${transaction.loanId}:${transaction.loanInstallmentIndex}',
    };
    final drafts = <FinanceTransaction>[];
    for (final loan in data.loans) {
      final schedule = LoanAmortization.calculate(
        loan,
        transactions: data.transactions,
        asOfDate: now,
      );
      for (final installment in schedule.installments) {
        final dueDate = installment.dueDate;
        if (dueDate.year > now.year ||
            (dueDate.year == now.year && dueDate.month > now.month)) {
          break;
        }
        final index = installment.installmentIndex;
        final key = '${loan.id}:$index';
        if (!existingInstallments.add(key)) continue;
        drafts.add(
          FinanceTransaction.create(
            kind: TransactionKind.expense,
            amount: installment.payment,
            categoryId: 'expense_loans',
            subcategory: 'EMI',
            description: '${loan.name} EMI',
            occurredAt: dueDate,
            attachments: const [],
            isDraft: true,
            loanId: loan.id,
            loanInstallmentIndex: index,
          ),
        );
      }
    }
    if (drafts.isEmpty) return data;

    final categories = [...data.categories];
    final categoryIndex =
        categories.indexWhere((category) => category.id == 'expense_loans');
    if (categoryIndex < 0) {
      categories.add(
        FinanceCategory(
          id: 'expense_loans',
          name: 'Loans & debt',
          kind: TransactionKind.expense,
          subcategories: const ['EMI'],
          iconKey: 'payments',
          subcategoryIconKeys: const {'EMI': 'payments'},
        ),
      );
    }
    return data.copyWith(
      transactions: [...data.transactions, ...drafts],
      categories: categories,
    );
  }
}
