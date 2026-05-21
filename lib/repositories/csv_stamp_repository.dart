import 'dart:io';

import 'package:nfc_time_tracking/models/stamp_event.dart';
import 'package:nfc_time_tracking/repositories/stamp_repository.dart';

class CsvStampRepository implements StampRepository {
  CsvStampRepository({
    File? file,
    File Function()? fileProvider,
    this.maxWriteRetries = 1,
  })  : _file = file,
        _fileProvider = fileProvider {
    if (_file == null && _fileProvider == null) {
      throw ArgumentError('Either file or fileProvider must be provided.');
    }
  }

  static const String header =
      'employeeId;timestampIso8601;timeZoneIana;utcOffsetMinutes';

  /// Vier-Spalten-Schema mit früherem Spaltennamen für die Zeitstempel-Spalte.
  static const String legacyFourColumnHeader =
      'employeeId;timestampUtc;timeZoneIana;utcOffsetMinutes';

  /// Frühere App-Versionen (nur UTC-Spalte).
  static const String legacyHeader = 'employeeId;timestamp';

  final File? _file;
  final File Function()? _fileProvider;
  final int maxWriteRetries;

  File get _resolvedFile => _fileProvider?.call() ?? _file!;

  @override
  Future<void> addStampEvent(StampEvent event) async {
    await _withWriteRetry(() async {
      await _ensureHeader();
      await _resolvedFile.writeAsString(
        '${event.toCsvRow()}\n',
        mode: FileMode.append,
        flush: true,
      );
    });
  }

  @override
  Future<int> addStampEventsIfAbsent(List<StampEvent> events) async {
    if (events.isEmpty) {
      return 0;
    }
    return _withWriteRetry(() async {
      await _ensureHeader();
      final existing = await getAllStampEvents();
      final keys = <String>{
        for (final e in existing) stampEventDedupeKey(e.employeeId, e.timestamp),
      };
      final buf = StringBuffer();
      var inserted = 0;
      for (final e in events) {
        final k = stampEventDedupeKey(e.employeeId, e.timestamp);
        if (keys.contains(k)) {
          continue;
        }
        keys.add(k);
        buf.write('${e.toCsvRow()}\n');
        inserted++;
      }
      if (inserted > 0) {
        await _resolvedFile.writeAsString(
          buf.toString(),
          mode: FileMode.append,
          flush: true,
        );
      }
      return inserted;
    });
  }

  @override
  Future<List<StampEvent>> getAllStampEvents() async {
    final file = _resolvedFile;
    if (!await file.exists()) {
      return [];
    }
    final lines = await file.readAsLines();
    final out = <StampEvent>[];
    for (final line in lines) {
      final t = line.trim();
      if (t.isEmpty ||
          t == header ||
          t == legacyHeader ||
          t == legacyFourColumnHeader) {
        continue;
      }
      try {
        out.add(StampEvent.fromCsvRow(t));
      } on FormatException {
        continue;
      }
    }
    return out;
  }

  @override
  Future<List<StampEvent>> getStampEventsForEmployee(String employeeId) async {
    final all = await getAllStampEvents();
    return all.where((event) => event.employeeId == employeeId).toList();
  }

  @override
  Future<StampEvent?> getLastStampEvent(String employeeId) async {
    final events = await getStampEventsForEmployee(employeeId);
    if (events.isEmpty) {
      return null;
    }
    return events.last;
  }

  Future<void> _ensureHeader() async {
    final file = _resolvedFile;
    if (!await file.exists()) {
      await file.create(recursive: true);
      await file.writeAsString('$header\n', flush: true);
      return;
    }

    final current = await file.readAsString();
    if (current.trim().isEmpty) {
      await file.writeAsString('$header\n', flush: true);
    }
  }

  Future<T> _withWriteRetry<T>(Future<T> Function() action) async {
    Object? lastError;
    for (var attempt = 0; attempt <= maxWriteRetries; attempt++) {
      try {
        return await action();
      } on FileSystemException catch (error) {
        lastError = error;
      }
    }
    throw lastError is Exception
        ? lastError
        : FileSystemException('Unknown write failure');
  }
}
