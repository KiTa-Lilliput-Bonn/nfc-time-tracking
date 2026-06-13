import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:nfc_time_tracking/services/storage_config_service.dart';

typedef CsvSaveDialog = Future<String?> Function({
  required String fileName,
  required List<int> bytes,
  String? dialogTitle,
});

/// Exportiert CSV-Dateien aus dem App-Speicher über den System-„Speichern unter“-Dialog.
class CsvExportService {
  CsvExportService({
    required StorageConfigService paths,
    CsvSaveDialog? saveDialog,
  })  : _paths = paths,
        _saveDialog = saveDialog ?? _defaultSaveDialog;

  final StorageConfigService _paths;
  final CsvSaveDialog _saveDialog;

  Future<bool> saveStampsCsv() {
    return _saveCsvFile(
      File(_paths.stampsFilePath),
      saveName: 'stamps.csv',
      missingMessage: 'Keine Stempeldatei vorhanden.',
    );
  }

  Future<bool> saveEmployeesCsv() {
    return _saveCsvFile(
      File(_paths.usersFilePath),
      saveName: 'employees.csv',
      missingMessage: 'Keine Mitarbeiterdatei vorhanden.',
    );
  }

  Future<bool> _saveCsvFile(
    File file, {
    required String saveName,
    required String missingMessage,
  }) async {
    if (!await file.exists()) {
      throw StateError(missingMessage);
    }
    final bytes = await file.readAsBytes();
    final savedPath = await _saveDialog(
      fileName: saveName,
      bytes: bytes,
      dialogTitle: 'CSV speichern',
    );
    return savedPath != null;
  }

  static Future<String?> _defaultSaveDialog({
    required String fileName,
    required List<int> bytes,
    String? dialogTitle,
  }) {
    return FilePicker.saveFile(
      dialogTitle: dialogTitle,
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: const ['csv'],
      bytes: Uint8List.fromList(bytes),
    );
  }
}
