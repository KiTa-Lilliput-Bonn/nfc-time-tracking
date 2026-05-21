import 'dart:io';

import 'package:nfc_time_tracking/services/storage_config_service.dart';
import 'package:share_plus/share_plus.dart';

/// Exportiert CSV-Dateien aus dem App-Speicher über den System-„Teilen“-Dialog.
class CsvExportService {
  CsvExportService({required StorageConfigService paths}) : _paths = paths;

  final StorageConfigService _paths;

  Future<void> shareStampsCsv() async {
    await _shareCsvFile(
      File(_paths.stampsFilePath),
      subjectName: 'Stempel',
      shareName: 'stamps.csv',
      missingMessage: 'Keine Stempeldatei vorhanden.',
    );
  }

  Future<void> shareEmployeesCsv() async {
    await _shareCsvFile(
      File(_paths.usersFilePath),
      subjectName: 'Mitarbeiter',
      shareName: 'employees.csv',
      missingMessage: 'Keine Mitarbeiterdatei vorhanden.',
    );
  }

  Future<void> shareBothCsv() async {
    final stamps = File(_paths.stampsFilePath);
    final users = File(_paths.usersFilePath);
    if (!await stamps.exists()) {
      throw StateError('Keine Stempeldatei vorhanden.');
    }
    if (!await users.exists()) {
      throw StateError('Keine Mitarbeiterdatei vorhanden.');
    }
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile(stamps.path, mimeType: 'text/csv', name: 'stamps.csv'),
          XFile(users.path, mimeType: 'text/csv', name: 'employees.csv'),
        ],
        subject: 'NFC Zeiterfassung – CSV-Export',
      ),
    );
  }

  Future<void> _shareCsvFile(
    File file, {
    required String subjectName,
    required String shareName,
    required String missingMessage,
  }) async {
    if (!await file.exists()) {
      throw StateError(missingMessage);
    }
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile(file.path, mimeType: 'text/csv', name: shareName),
        ],
        subject: 'NFC Zeiterfassung – $subjectName',
      ),
    );
  }
}
