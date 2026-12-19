import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';

import '../models/finance_data.dart';

class AccountBackupService {
  Future<String?> save(FinanceData data) {
    final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final bytes = Uint8List.fromList(
      utf8.encode(jsonEncode(data.toJson())),
    );
    return FilePicker.platform.saveFile(
      dialogTitle: 'Save Talli backup',
      fileName: 'talli_backup_$timestamp.json',
      type: FileType.custom,
      allowedExtensions: const ['json'],
      bytes: bytes,
    );
  }
}
