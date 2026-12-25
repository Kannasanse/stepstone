import 'package:finance_tracker/models/finance_data.dart';
import 'package:finance_tracker/services/finance_csv_backup_service.dart';
import 'package:finance_tracker/services/google_drive_backup_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('merges cloud records before upload and records the successful sync',
      () async {
    final remote = FinanceData(
      transactions: [
        _transaction('shared', 20),
        _transaction('cloud-only', 30),
      ],
      categories: FinanceData.defaultCategories(),
    );
    final local = FinanceData(
      transactions: [
        _transaction('shared', 10),
        _transaction('local-only', 5),
      ],
      categories: FinanceData.defaultCategories(),
    );
    final service = _MemoryCloudBackupService(
      remoteBackup: FinanceCsvBackupService.export(remote),
    );
    final preferences = await SharedPreferences.getInstance();
    FinanceData? savedLocal;

    final result = await GoogleDriveBackupCoordinator(
      service: service,
      preferences: preferences,
    ).sync(
      currentData: local,
      accountEmail: 'user@example.com',
      saveLocal: (data) async => savedLocal = data,
    );

    final transactions = {
      for (final transaction in result.data.transactions)
        transaction.id: transaction,
    };
    expect(
        transactions.keys, containsAll(['shared', 'cloud-only', 'local-only']));
    expect(transactions['shared']!.amount, 20);
    expect(savedLocal, same(result.data));
    expect(
      FinanceCsvBackupService.importBackup(
        service.uploadedBackup!,
        FinanceData.initial(),
      ).data.transactions,
      hasLength(3),
    );
    expect(result.accountEmail, 'user@example.com');
    expect(result.syncedAt, service.syncedAt);
    expect(
      preferences.getString(lastGoogleDriveSyncPreferenceKey),
      service.syncedAt.toIso8601String(),
    );
    expect(
      preferences.getString(lastGoogleDriveSyncAccountPreferenceKey),
      'user@example.com',
    );
  });

  test('uploads local data when no cloud snapshot exists', () async {
    final service = _MemoryCloudBackupService();
    final preferences = await SharedPreferences.getInstance();
    var localSaveCalled = false;
    final local = FinanceData.initial();

    final result = await GoogleDriveBackupCoordinator(
      service: service,
      preferences: preferences,
    ).sync(
      currentData: local,
      accountEmail: 'user@example.com',
      saveLocal: (_) async => localSaveCalled = true,
    );

    expect(result.data, same(local));
    expect(localSaveCalled, isFalse);
    expect(service.uploadedBackup, isNotNull);
  });

  test('does not upload or mark success for an invalid cloud backup', () async {
    final service =
        _MemoryCloudBackupService(remoteBackup: 'not a Talli backup');
    final preferences = await SharedPreferences.getInstance();

    await expectLater(
      GoogleDriveBackupCoordinator(
        service: service,
        preferences: preferences,
      ).sync(
        currentData: FinanceData.initial(),
        accountEmail: 'user@example.com',
        saveLocal: (_) async {},
      ),
      throwsA(isA<CsvBackupException>()),
    );

    expect(service.uploadedBackup, isNull);
    expect(
      preferences.getString(lastGoogleDriveSyncPreferenceKey),
      isNull,
    );
  });
}

FinanceTransaction _transaction(String id, double amount) =>
    FinanceTransaction.create(
      id: id,
      kind: TransactionKind.expense,
      amount: amount,
      categoryId: 'expense_food',
      subcategory: 'Groceries',
      description: id,
      occurredAt: DateTime(2026, 1, 1),
      attachments: const [],
    );

class _MemoryCloudBackupService implements CloudBackupService {
  _MemoryCloudBackupService({
    this.remoteBackup,
    DateTime? syncedAt,
  }) : syncedAt = syncedAt ?? DateTime.utc(2026, 12, 25, 5, 0);

  final String? remoteBackup;
  final DateTime syncedAt;
  String? uploadedBackup;

  @override
  Future<String?> restoreSignedInAccount() async => 'user@example.com';

  @override
  Future<String> signIn() async => 'user@example.com';

  @override
  Future<void> signOut() async {}

  @override
  Future<String?> downloadBackup() async => remoteBackup;

  @override
  Future<DateTime> uploadBackup(String csv) async {
    uploadedBackup = csv;
    return syncedAt;
  }
}
