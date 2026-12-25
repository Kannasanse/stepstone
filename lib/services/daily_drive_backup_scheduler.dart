import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'google_drive_backup_service.dart';
import 'local_finance_store.dart';

const _dailyDriveBackupTask = 'talliDailyGoogleDriveBackup';
const _dailyDriveBackupUniqueName = 'talli-daily-google-drive-backup';

class DailyDriveBackupScheduler {
  static Future<void>? _initialization;

  static Future<void> _ensureInitialized() async {
    final existing = _initialization;
    if (existing != null) {
      await existing;
      return;
    }

    final initialization =
        Workmanager().initialize(_driveBackupCallbackDispatcher);
    _initialization = initialization;
    try {
      await initialization;
    } catch (_) {
      if (identical(_initialization, initialization)) _initialization = null;
      rethrow;
    }
  }

  static Future<void> scheduleDaily() async {
    await _ensureInitialized();
    await Workmanager().registerPeriodicTask(
      _dailyDriveBackupUniqueName,
      _dailyDriveBackupTask,
      frequency: const Duration(days: 1),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      constraints: Constraints(networkType: NetworkType.connected),
    );
  }

  static Future<void> cancel() async {
    await _ensureInitialized();
    await Workmanager().cancelByUniqueName(_dailyDriveBackupUniqueName);
  }
}

@pragma('vm:entry-point')
void _driveBackupCallbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    if (task != _dailyDriveBackupTask) return true;
    final preferences = await SharedPreferences.getInstance();
    try {
      final service = GoogleDriveBackupService();
      final accountEmail = await service.restoreSignedInAccount();
      if (accountEmail == null) {
        throw const GoogleDriveSyncException(
          'The signed-in Google account is unavailable for background sync.',
        );
      }
      final store = LocalFinanceStore(preferences);
      await GoogleDriveBackupCoordinator(
        service: service,
        preferences: preferences,
      ).sync(
        currentData: await store.load(),
        accountEmail: accountEmail,
        saveLocal: (_) async {},
      );
      return true;
    } catch (error) {
      await preferences.setString(
        googleDriveSyncErrorPreferenceKey,
        'Daily backup failed: $error',
      );
      return false;
    }
  });
}
