import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import '../models/upi_payment.dart';

abstract interface class UpiPaymentStore {
  Future<void> initialize();
  Future<void> insert(UpiPaymentAttempt attempt);
  Future<void> update(UpiPaymentAttempt attempt);
  Future<List<UpiPaymentAttempt>> getAll();
  Future<String?> categoryIdForVendor(String? vpa);
  Future<void> rememberVendorCategory(String? vpa, String categoryId);
  Future<String> exportCsv();
}

class MemoryUpiPaymentStore implements UpiPaymentStore {
  final Map<String, UpiPaymentAttempt> _attempts = {};
  final Map<String, String> _vendorCategories = {};

  @override
  Future<void> initialize() async {}

  @override
  Future<void> insert(UpiPaymentAttempt attempt) async {
    if (_attempts.containsKey(attempt.id)) {
      throw StateError('A UPI payment attempt with this ID already exists.');
    }
    _attempts[attempt.id] = attempt;
  }

  @override
  Future<void> update(UpiPaymentAttempt attempt) async {
    if (!_attempts.containsKey(attempt.id)) {
      throw StateError('The UPI payment attempt does not exist.');
    }
    _attempts[attempt.id] = attempt;
  }

  @override
  Future<List<UpiPaymentAttempt>> getAll() async {
    final attempts = _attempts.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return attempts;
  }

  @override
  Future<String?> categoryIdForVendor(String? vpa) async =>
      vpa == null ? null : _vendorCategories[_normalizeVpa(vpa)];

  @override
  Future<void> rememberVendorCategory(String? vpa, String categoryId) async {
    if (vpa == null || vpa.trim().isEmpty) return;
    _vendorCategories[_normalizeVpa(vpa)] = categoryId;
  }

  @override
  Future<String> exportCsv() async => _encodeCsv(await getAll());
}

class SqliteUpiPaymentStore implements UpiPaymentStore {
  Database? _database;

  @override
  Future<void> initialize() async {
    if (_database != null) return;
    final databasesPath = await getDatabasesPath();
    _database = await openDatabase(
      path.join(databasesPath, 'talli_upi_payments.db'),
      version: 1,
      onCreate: (database, version) async {
        await database.execute('''
          CREATE TABLE upi_attempts (
            id TEXT PRIMARY KEY,
            created_at TEXT NOT NULL,
            raw_qr TEXT NOT NULL,
            payee_vpa TEXT,
            payee_name TEXT,
            merchant_code TEXT,
            qr_transaction_ref TEXT,
            amount REAL NOT NULL,
            category_id TEXT NOT NULL,
            category TEXT NOT NULL,
            subcategory TEXT NOT NULL,
            amount_appended INTEGER NOT NULL,
            upi_app TEXT,
            result_code INTEGER,
            raw_response TEXT,
            status TEXT NOT NULL,
            status_source TEXT,
            upi_ref TEXT,
            note TEXT
          )
        ''');
        await database.execute('''
          CREATE TABLE vendor_categories (
            vpa_key TEXT PRIMARY KEY,
            category_id TEXT NOT NULL
          )
        ''');
      },
    );
  }

  Future<Database> get _db async {
    if (_database == null) await initialize();
    return _database!;
  }

  @override
  Future<void> insert(UpiPaymentAttempt attempt) async {
    await (await _db).insert(
      'upi_attempts',
      attempt.toMap(),
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
  }

  @override
  Future<void> update(UpiPaymentAttempt attempt) async {
    final changed = await (await _db).update(
      'upi_attempts',
      attempt.toMap(),
      where: 'id = ?',
      whereArgs: [attempt.id],
    );
    if (changed != 1) {
      throw StateError('The UPI payment attempt does not exist.');
    }
  }

  @override
  Future<List<UpiPaymentAttempt>> getAll() async {
    final rows = await (await _db).query(
      'upi_attempts',
      orderBy: 'created_at DESC',
    );
    return rows.map(UpiPaymentAttempt.fromMap).toList();
  }

  @override
  Future<String?> categoryIdForVendor(String? vpa) async {
    if (vpa == null || vpa.trim().isEmpty) return null;
    final rows = await (await _db).query(
      'vendor_categories',
      columns: ['category_id'],
      where: 'vpa_key = ?',
      whereArgs: [_normalizeVpa(vpa)],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['category_id'] as String?;
  }

  @override
  Future<void> rememberVendorCategory(String? vpa, String categoryId) async {
    if (vpa == null || vpa.trim().isEmpty) return;
    await (await _db).insert(
      'vendor_categories',
      {'vpa_key': _normalizeVpa(vpa), 'category_id': categoryId},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<String> exportCsv() async => _encodeCsv(await getAll());
}

String _normalizeVpa(String vpa) => vpa.trim().toLowerCase();

String _encodeCsv(List<UpiPaymentAttempt> attempts) {
  const headers = [
    'id',
    'created_at',
    'raw_qr',
    'payee_vpa',
    'payee_name',
    'merchant_code',
    'qr_transaction_ref',
    'amount',
    'category_id',
    'category',
    'subcategory',
    'amount_appended',
    'upi_app',
    'result_code',
    'raw_response',
    'status',
    'status_source',
    'upi_ref',
    'note',
  ];
  String escape(Object? value) {
    final text = value?.toString() ?? '';
    return '"${text.replaceAll('"', '""')}"';
  }

  final lines = <String>[headers.map(escape).join(',')];
  for (final attempt in attempts) {
    final values = [
      attempt.id,
      attempt.createdAt.toIso8601String(),
      attempt.rawQr,
      attempt.payeeVpa,
      attempt.payeeName,
      attempt.merchantCode,
      attempt.qrTransactionReference,
      attempt.amount,
      attempt.categoryId,
      attempt.category,
      attempt.subcategory,
      attempt.amountAppended,
      attempt.upiApp,
      attempt.resultCode,
      attempt.rawResponse,
      attempt.status.name.toUpperCase(),
      attempt.statusSource?.name.toUpperCase(),
      attempt.upiReference,
      attempt.note,
    ];
    lines.add(values.map(escape).join(','));
  }
  return lines.join('\r\n');
}
