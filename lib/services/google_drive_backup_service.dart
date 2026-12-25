import 'dart:convert';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/finance_data.dart';
import 'finance_csv_backup_service.dart';

const _googleDriveAppDataScope =
    'https://www.googleapis.com/auth/drive.appdata';
const _googleDriveBackupFilename = 'talli_account_backup.csv';
const _googleServerClientId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

const lastGoogleDriveSyncPreferenceKey = 'google_drive_last_sync_v1';
const lastGoogleDriveSyncAccountPreferenceKey =
    'google_drive_last_sync_account_v1';
const googleDriveSyncErrorPreferenceKey = 'google_drive_sync_error_v1';
const googleDriveAccountEmailPreferenceKey = 'google_drive_account_email_v1';

class GoogleDriveSyncException implements Exception {
  const GoogleDriveSyncException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract interface class CloudBackupService {
  Future<String?> restoreSignedInAccount();
  Future<String> signIn();
  Future<void> signOut();
  Future<String?> downloadBackup();
  Future<DateTime> uploadBackup(String csv);
}

class GoogleDriveBackupService implements CloudBackupService {
  GoogleDriveBackupService({http.Client? client})
      : _client = client ?? http.Client();

  static Future<void>? _initialization;

  final http.Client _client;
  GoogleSignInAccount? _account;

  Future<void> _ensureInitialized() async {
    final existing = _initialization;
    if (existing != null) {
      await existing;
      return;
    }

    final initialization = GoogleSignIn.instance.initialize(
      serverClientId:
          _googleServerClientId.isEmpty ? null : _googleServerClientId,
    );
    _initialization = initialization;
    try {
      await initialization;
    } catch (_) {
      if (identical(_initialization, initialization)) _initialization = null;
      rethrow;
    }
  }

  @override
  Future<String?> restoreSignedInAccount() async {
    await _ensureInitialized();
    final pending = GoogleSignIn.instance.attemptLightweightAuthentication();
    if (pending == null) return null;
    _account = await pending;
    return _account?.email;
  }

  @override
  Future<String> signIn() async {
    await _ensureInitialized();
    final account = await GoogleSignIn.instance.authenticate();
    await account.authorizationClient.authorizeScopes(
      const [_googleDriveAppDataScope],
    );
    _account = account;
    return account.email;
  }

  @override
  Future<void> signOut() async {
    await _ensureInitialized();
    await GoogleSignIn.instance.signOut();
    _account = null;
  }

  @override
  Future<String?> downloadBackup() async {
    final headers = await _authorizationHeaders();
    final response = await _client
        .get(
          Uri.https('www.googleapis.com', '/drive/v3/files', {
            'q': "name = '$_googleDriveBackupFilename' and "
                "'appDataFolder' in parents and trashed = false",
            'spaces': 'appDataFolder',
            'pageSize': '1',
            'orderBy': 'modifiedTime desc',
            'fields': 'files(id,name)',
          }),
          headers: headers,
        )
        .timeout(const Duration(seconds: 30));
    _ensureSuccess(response);

    final files = _decodeObject(response.body)['files'];
    if (files is! List || files.isEmpty) return null;
    final file = files.first;
    final fileId = file is Map<String, dynamic> ? file['id'] : null;
    if (fileId is! String || fileId.isEmpty) {
      throw const GoogleDriveSyncException(
        'Google Drive returned an invalid backup file.',
      );
    }

    final download = await _client
        .get(
          Uri.https(
            'www.googleapis.com',
            '/drive/v3/files/$fileId',
            {'alt': 'media'},
          ),
          headers: headers,
        )
        .timeout(const Duration(seconds: 60));
    _ensureSuccess(download);
    return download.body;
  }

  @override
  Future<DateTime> uploadBackup(String csv) async {
    final headers = await _authorizationHeaders();
    final existingId = await _findBackupId(headers);
    late final http.Response response;
    if (existingId == null) {
      final boundary = 'talli_${DateTime.now().microsecondsSinceEpoch}';
      final metadata = jsonEncode({
        'name': _googleDriveBackupFilename,
        'mimeType': 'text/csv',
        'parents': ['appDataFolder'],
      });
      final body = '--$boundary\r\n'
          'Content-Type: application/json; charset=UTF-8\r\n\r\n'
          '$metadata\r\n'
          '--$boundary\r\n'
          'Content-Type: text/csv; charset=UTF-8\r\n\r\n'
          '$csv\r\n'
          '--$boundary--\r\n';
      response = await _client
          .post(
            Uri.https('www.googleapis.com', '/upload/drive/v3/files', {
              'uploadType': 'multipart',
              'fields': 'id,modifiedTime',
            }),
            headers: {
              ...headers,
              'Content-Type': 'multipart/related; boundary=$boundary',
            },
            body: body,
          )
          .timeout(const Duration(seconds: 60));
    } else {
      response = await _client
          .patch(
            Uri.https(
              'www.googleapis.com',
              '/upload/drive/v3/files/$existingId',
              {
                'uploadType': 'media',
                'fields': 'id,modifiedTime',
              },
            ),
            headers: {
              ...headers,
              'Content-Type': 'text/csv; charset=UTF-8',
            },
            body: csv,
          )
          .timeout(const Duration(seconds: 60));
    }
    _ensureSuccess(response);

    final modifiedTime = _decodeObject(response.body)['modifiedTime'];
    if (modifiedTime is String) {
      final parsed = DateTime.tryParse(modifiedTime);
      if (parsed != null) return parsed.toUtc();
    }
    return DateTime.now().toUtc();
  }

  Future<Map<String, String>> _authorizationHeaders() async {
    if (_account == null) await restoreSignedInAccount();
    final account = _account;
    if (account == null) {
      throw const GoogleDriveSyncException(
        'Sign in with Google in Settings to sync your backup.',
      );
    }
    final headers = await account.authorizationClient.authorizationHeaders(
      const [_googleDriveAppDataScope],
    );
    if (headers == null) {
      throw const GoogleDriveSyncException(
        'Google Drive access needs to be renewed. Sign in again in Settings.',
      );
    }
    return headers;
  }

  Future<String?> _findBackupId(Map<String, String> headers) async {
    final response = await _client
        .get(
          Uri.https('www.googleapis.com', '/drive/v3/files', {
            'q': "name = '$_googleDriveBackupFilename' and "
                "'appDataFolder' in parents and trashed = false",
            'spaces': 'appDataFolder',
            'pageSize': '1',
            'orderBy': 'modifiedTime desc',
            'fields': 'files(id)',
          }),
          headers: headers,
        )
        .timeout(const Duration(seconds: 30));
    _ensureSuccess(response);
    final files = _decodeObject(response.body)['files'];
    if (files is! List || files.isEmpty) return null;
    final file = files.first;
    final id = file is Map<String, dynamic> ? file['id'] : null;
    if (id is! String || id.isEmpty) {
      throw const GoogleDriveSyncException(
        'Google Drive returned an invalid backup file.',
      );
    }
    return id;
  }

  Map<String, dynamic> _decodeObject(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
    } on FormatException {
      throw const GoogleDriveSyncException(
        'Google Drive returned an unreadable response.',
      );
    }
    throw const GoogleDriveSyncException(
      'Google Drive returned an unreadable response.',
    );
  }

  void _ensureSuccess(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw GoogleDriveSyncException(
        'Google Drive denied access (HTTP ${response.statusCode}). '
        'Reconnect your account in Settings and check that the Drive API is enabled.',
      );
    }
    throw GoogleDriveSyncException(
      'Google Drive sync failed (HTTP ${response.statusCode}). Try again later.',
    );
  }
}

class GoogleDriveSyncResult {
  const GoogleDriveSyncResult({
    required this.data,
    required this.syncedAt,
    required this.accountEmail,
  });

  final FinanceData data;
  final DateTime syncedAt;
  final String accountEmail;
}

class GoogleDriveBackupCoordinator {
  const GoogleDriveBackupCoordinator({
    required this.service,
    required this.preferences,
  });

  final CloudBackupService service;
  final SharedPreferences preferences;

  Future<GoogleDriveSyncResult> sync({
    required FinanceData currentData,
    required String accountEmail,
    required Future<void> Function(FinanceData data) saveLocal,
  }) async {
    final remoteBackup = await service.downloadBackup();
    final mergedData = remoteBackup == null
        ? currentData
        : FinanceCsvBackupService.importBackup(remoteBackup, currentData).data;
    if (!identical(mergedData, currentData)) await saveLocal(mergedData);

    final syncedAt = await service.uploadBackup(
      FinanceCsvBackupService.export(mergedData),
    );
    final timestampSaved = await preferences.setString(
      lastGoogleDriveSyncPreferenceKey,
      syncedAt.toUtc().toIso8601String(),
    );
    if (!timestampSaved) {
      throw StateError('The Google Drive sync time could not be saved.');
    }
    final accountSaved = await preferences.setString(
      lastGoogleDriveSyncAccountPreferenceKey,
      accountEmail,
    );
    if (!accountSaved) {
      throw StateError('The Google Drive account could not be saved.');
    }
    final connectedAccountSaved = await preferences.setString(
      googleDriveAccountEmailPreferenceKey,
      accountEmail,
    );
    if (!connectedAccountSaved) {
      throw StateError('The Google Drive account could not be saved.');
    }
    await preferences.remove(googleDriveSyncErrorPreferenceKey);

    return GoogleDriveSyncResult(
      data: mergedData,
      syncedAt: syncedAt,
      accountEmail: accountEmail,
    );
  }
}
