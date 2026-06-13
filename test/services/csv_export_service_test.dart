import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_time_tracking/services/csv_export_service.dart';
import 'package:nfc_time_tracking/services/storage_config_service.dart';

void main() {
  late Directory tempDir;
  late StorageConfigService paths;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('csv_export_test_');
    paths = StorageConfigService(
      stampsFilePath: '${tempDir.path}/stamps.csv',
      usersFilePath: '${tempDir.path}/employees.csv',
    );
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('saveStampsCsv throws when stamps file is missing', () async {
    final service = CsvExportService(paths: paths);

    expect(
      () => service.saveStampsCsv(),
      throwsA(isA<StateError>().having((e) => e.message, 'message', 'Keine Stempeldatei vorhanden.')),
    );
  });

  test('saveEmployeesCsv throws when employees file is missing', () async {
    final service = CsvExportService(paths: paths);

    expect(
      () => service.saveEmployeesCsv(),
      throwsA(isA<StateError>().having((e) => e.message, 'message', 'Keine Mitarbeiterdatei vorhanden.')),
    );
  });

  test('saveStampsCsv returns false when save dialog is cancelled', () async {
    await File(paths.stampsFilePath).writeAsString('employeeId;timestamp;type\n');

    final service = CsvExportService(
      paths: paths,
      saveDialog: ({required fileName, required bytes, dialogTitle}) async => null,
    );

    expect(await service.saveStampsCsv(), isFalse);
  });

  test('saveStampsCsv returns true and passes file bytes to save dialog', () async {
    const content = 'employeeId;timestamp;type\n1;2026-01-01;in\n';
    await File(paths.stampsFilePath).writeAsString(content);

    String? capturedFileName;
    List<int>? capturedBytes;
    String? capturedTitle;

    final service = CsvExportService(
      paths: paths,
      saveDialog: ({required fileName, required bytes, dialogTitle}) async {
        capturedFileName = fileName;
        capturedBytes = bytes;
        capturedTitle = dialogTitle;
        return '/tmp/stamps.csv';
      },
    );

    expect(await service.saveStampsCsv(), isTrue);
    expect(capturedFileName, 'stamps.csv');
    expect(capturedBytes, utf8.encode(content));
    expect(capturedTitle, 'CSV speichern');
  });

  test('saveEmployeesCsv returns true with employees file name', () async {
    const content = 'id;name;nfcTagId\n1;Max;tag\n';
    await File(paths.usersFilePath).writeAsString(content);

    String? capturedFileName;

    final service = CsvExportService(
      paths: paths,
      saveDialog: ({required fileName, required bytes, dialogTitle}) async {
        capturedFileName = fileName;
        return '/tmp/employees.csv';
      },
    );

    expect(await service.saveEmployeesCsv(), isTrue);
    expect(capturedFileName, 'employees.csv');
  });
}
