import '../models/finance_data.dart';

class ScheduledPaymentService {
  const ScheduledPaymentService._();

  static FinanceData generateDueDrafts(FinanceData data, DateTime now) {
    final schedulesById = {
      for (final payment in data.scheduledPayments) payment.id: payment,
    };
    final transactions = data.transactions.where((transaction) {
      if (!transaction.isDraft || transaction.scheduledPaymentId == null) {
        return true;
      }
      final payment = schedulesById[transaction.scheduledPaymentId];
      final occurrence = transaction.scheduledPaymentOccurrence;
      return payment != null &&
          payment.isActive &&
          occurrence == payment.nextDueDate &&
          transaction.description == payment.title &&
          transaction.amount == payment.amount &&
          transaction.categoryId == payment.categoryId &&
          transaction.subcategory == payment.subcategory;
    }).toList();

    final existingOccurrences = {
      for (final transaction in transactions)
        if (transaction.scheduledPaymentId != null &&
            transaction.scheduledPaymentOccurrence != null)
          _occurrenceKey(
            transaction.scheduledPaymentId!,
            transaction.scheduledPaymentOccurrence!,
          ),
    };
    final drafts = <FinanceTransaction>[];
    for (final payment in data.scheduledPayments) {
      if (!payment.isActive ||
          payment.nextDueDate.isAfter(now) ||
          !existingOccurrences.add(
            _occurrenceKey(payment.id, payment.nextDueDate),
          )) {
        continue;
      }
      drafts.add(
        FinanceTransaction.create(
          kind: TransactionKind.expense,
          amount: payment.amount,
          categoryId: payment.categoryId,
          subcategory: payment.subcategory,
          description: payment.title,
          occurredAt: payment.nextDueDate,
          attachments: const [],
          isDraft: true,
          scheduledPaymentId: payment.id,
          scheduledPaymentOccurrence: payment.nextDueDate,
        ),
      );
    }

    if (drafts.isEmpty && transactions.length == data.transactions.length) {
      return data;
    }
    return data.copyWith(transactions: [...transactions, ...drafts]);
  }

  static FinanceData recordConfirmedPayment(
    FinanceData data,
    FinanceTransaction transaction,
  ) {
    if (transaction.isDraft ||
        transaction.scheduledPaymentId == null ||
        transaction.scheduledPaymentOccurrence == null) {
      return data;
    }
    final paymentIndex = data.scheduledPayments.indexWhere(
      (payment) => payment.id == transaction.scheduledPaymentId,
    );
    if (paymentIndex < 0) return data;
    final payment = data.scheduledPayments[paymentIndex];
    if (!payment.isActive ||
        payment.nextDueDate != transaction.scheduledPaymentOccurrence) {
      return data;
    }

    final nextDueDate = payment.nextOccurrenceAfter(
      transaction.scheduledPaymentOccurrence!,
    );
    final payments = [...data.scheduledPayments];
    payments[paymentIndex] = nextDueDate == null
        ? payment.copyWith(isActive: false)
        : payment.copyWith(nextDueDate: nextDueDate);
    return data.copyWith(scheduledPayments: payments);
  }

  static String _occurrenceKey(String paymentId, DateTime date) =>
      '$paymentId:${date.year}-${date.month}-${date.day}';
}
