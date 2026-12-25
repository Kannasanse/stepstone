import 'package:finance_tracker/models/finance_data.dart';
import 'package:finance_tracker/services/scheduled_payment_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('creates a single draft only when a scheduled payment is due', () {
    final payment = _payment(
      id: 'monthly',
      startDate: DateTime(2026, 1, 31),
      nextDueDate: DateTime(2026, 1, 31),
      recurrence: ScheduledPaymentRecurrence.monthly,
    );
    final data = _data([payment]);

    expect(
      identical(
        ScheduledPaymentService.generateDueDrafts(
          data,
          DateTime(2026, 1, 30, 12),
        ),
        data,
      ),
      isTrue,
    );

    final due = ScheduledPaymentService.generateDueDrafts(
      data,
      DateTime(2026, 1, 31, 12),
    );
    expect(due.transactions, hasLength(1));
    expect(due.transactions.single.description, 'Internet');
    expect(due.transactions.single.amount, 25.5);
    expect(due.transactions.single.isDraft, isTrue);
    expect(due.transactions.single.scheduledPaymentId, payment.id);
    expect(
      due.transactions.single.scheduledPaymentOccurrence,
      DateTime(2026, 1, 31),
    );
    expect(
      identical(
        ScheduledPaymentService.generateDueDrafts(
          due,
          DateTime(2026, 1, 31, 12),
        ),
        due,
      ),
      isTrue,
    );
  });

  test('advances monthly dates without drifting from the start day', () {
    final payment = _payment(
      startDate: DateTime(2026, 1, 31),
      nextDueDate: DateTime(2026, 1, 31),
      recurrence: ScheduledPaymentRecurrence.monthly,
    );

    expect(
      payment.nextOccurrenceAfter(DateTime(2026, 1, 31)),
      DateTime(2026, 2, 28),
    );
    expect(
      payment.nextOccurrenceAfter(DateTime(2026, 2, 28)),
      DateTime(2026, 3, 31),
    );
    expect(
      payment.nextUpcomingAfter(DateTime(2026, 2, 28, 12)),
      DateTime(2026, 3, 31),
    );
  });

  test('confirming a payment advances recurrence or completes one-time items',
      () {
    final monthly = _payment(
      id: 'monthly',
      startDate: DateTime(2026, 1, 31),
      nextDueDate: DateTime(2026, 1, 31),
      recurrence: ScheduledPaymentRecurrence.monthly,
    );
    final oneTime = _payment(
      id: 'once',
      recurrence: ScheduledPaymentRecurrence.oneTime,
    );
    final data = _data([monthly, oneTime]);
    final drafts = ScheduledPaymentService.generateDueDrafts(
      data,
      DateTime(2026, 1, 31, 12),
    );
    final monthlyDraft = drafts.transactions.firstWhere(
      (transaction) => transaction.scheduledPaymentId == monthly.id,
    );
    final monthlyConfirmed = monthlyDraft.withDraftStatus(false);
    final afterMonthly = ScheduledPaymentService.recordConfirmedPayment(
      drafts.copyWith(
        transactions: [
          for (final transaction in drafts.transactions)
            transaction.id == monthlyDraft.id ? monthlyConfirmed : transaction,
        ],
      ),
      monthlyConfirmed,
    );
    expect(
      afterMonthly.scheduledPayments
          .firstWhere((payment) => payment.id == monthly.id)
          .nextDueDate,
      DateTime(2026, 2, 28),
    );

    final oneTimeDraft = drafts.transactions.firstWhere(
      (transaction) => transaction.scheduledPaymentId == oneTime.id,
    );
    final oneTimeConfirmed = oneTimeDraft.withDraftStatus(false);
    final afterOneTime = ScheduledPaymentService.recordConfirmedPayment(
      drafts.copyWith(
        transactions: [
          for (final transaction in drafts.transactions)
            transaction.id == oneTimeDraft.id ? oneTimeConfirmed : transaction,
        ],
      ),
      oneTimeConfirmed,
    );
    expect(
      afterOneTime.scheduledPayments
          .firstWhere((payment) => payment.id == oneTime.id)
          .isActive,
      isFalse,
    );
  });

  test('removing a schedule clears its pending payment draft', () {
    final payment = _payment(
      startDate: DateTime(2026, 1, 1),
      nextDueDate: DateTime(2026, 1, 1),
      recurrence: ScheduledPaymentRecurrence.oneTime,
    );
    final withDraft = ScheduledPaymentService.generateDueDrafts(
      _data([payment]),
      DateTime(2026, 1, 1, 12),
    );

    final withoutSchedule = ScheduledPaymentService.generateDueDrafts(
      withDraft.copyWith(scheduledPayments: const []),
      DateTime(2026, 1, 1, 12),
    );

    expect(withoutSchedule.transactions, isEmpty);
  });
}

FinanceData _data(List<FinanceScheduledPayment> payments) => FinanceData(
      transactions: const [],
      categories: FinanceData.defaultCategories(),
      scheduledPayments: payments,
    );

FinanceScheduledPayment _payment({
  String id = 'scheduled-1',
  DateTime? startDate,
  DateTime? nextDueDate,
  ScheduledPaymentRecurrence recurrence = ScheduledPaymentRecurrence.oneTime,
}) {
  final start = startDate ?? DateTime(2026, 1, 1);
  return FinanceScheduledPayment(
    id: id,
    title: 'Internet',
    amount: 25.5,
    categoryId: 'expense_home',
    subcategory: 'Utilities',
    recurrence: recurrence,
    startDate: start,
    nextDueDate: nextDueDate ?? start,
  );
}
