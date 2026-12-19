import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../models/finance_data.dart';

class AttachmentStorage {
  Future<AttachmentRef> copyIntoAppStorage({
    required String sourcePath,
    required String name,
    required bool isImage,
  }) async {
    final source = File(sourcePath);
    if (!await source.exists()) {
      throw FileSystemException(
        'The selected attachment was not found.',
        sourcePath,
      );
    }

    final documents = await getApplicationDocumentsDirectory();
    final directory = Directory(
      '${documents.path}${Platform.pathSeparator}attachments',
    );
    await directory.create(recursive: true);

    final safeName = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final target = File(
      '${directory.path}${Platform.pathSeparator}${const Uuid().v4()}_$safeName',
    );
    await source.copy(target.path);
    return AttachmentRef(path: target.path, name: name, isImage: isImage);
  }

  Future<void> delete(AttachmentRef attachment) async {
    final file = File(attachment.path);
    if (await file.exists()) await file.delete();
  }
}
