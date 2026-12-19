import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/finance_data.dart';

class LocalFinanceStore {
  LocalFinanceStore(this._preferences);

  static const _storageKey = 'finance_tracker_data_v1';
  final SharedPreferences _preferences;

  Future<FinanceData> load() async {
    final raw = _preferences.getString(_storageKey);
    if (raw == null) return FinanceData.initial();

    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('Saved finance data is not an object.');
    }
    return FinanceData.fromJson(decoded);
  }

  Future<void> save(FinanceData data) async {
    final saved = await _preferences.setString(
      _storageKey,
      jsonEncode(data.toJson()),
    );
    if (!saved) {
      throw StateError('The device could not save finance data.');
    }
  }
}
