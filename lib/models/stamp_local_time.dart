import 'package:nfc_time_tracking/models/stamp_event.dart';

/// Lokale Wandzeit zum Erfassungszeitpunkt aus UTC-Instant + gespeichertem Offset.
///
/// Ohne Snapshot ([StampEvent.capturedUtcOffsetMinutes]) Fallback auf
/// [DateTime.toLocal] (Legacy-CSV).
DateTime stampLocalWallClock(StampEvent event) {
  final offsetMin = event.capturedUtcOffsetMinutes;
  if (offsetMin != null) {
    return event.timestamp.toUtc().add(Duration(minutes: offsetMin));
  }
  return event.timestamp.toLocal();
}

bool isSameLocalCalendarDay(DateTime localWallA, DateTime localWallB) {
  return localWallA.year == localWallB.year &&
      localWallA.month == localWallB.month &&
      localWallA.day == localWallB.day;
}

String _twoDigits(int n) => n.toString().padLeft(2, '0');

String _threeDigits(int n) => n.toString().padLeft(3, '0');

/// `±HH:MM` aus Minuten relativ zu UTC (z. B. +120 → `+02:00`, -330 → `-05:30`).
String _utcOffsetMinutesToIso8601Suffix(int offsetMinutes) {
  final sign = offsetMinutes >= 0 ? '+' : '-';
  final abs = offsetMinutes.abs();
  final hours = abs ~/ 60;
  final minutes = abs % 60;
  return '$sign${_twoDigits(hours)}:${_twoDigits(minutes)}';
}

/// ISO-8601 für Export: mit Offset und lokaler Wandzeit, wenn Snapshot-Offset
/// vorliegt; sonst UTC mit `Z` (Legacy).
String formatInstantIso8601ForExport(
  DateTime timestampUtc,
  int? capturedUtcOffsetMinutes,
) {
  if (capturedUtcOffsetMinutes == null) {
    return timestampUtc.toUtc().toIso8601String();
  }
  final wall = timestampUtc
      .toUtc()
      .add(Duration(minutes: capturedUtcOffsetMinutes));
  final date = '${wall.year.toString().padLeft(4, '0')}-'
      '${_twoDigits(wall.month)}-${_twoDigits(wall.day)}T'
      '${_twoDigits(wall.hour)}:${_twoDigits(wall.minute)}:'
      '${_twoDigits(wall.second)}.${_threeDigits(wall.millisecond)}';
  return '$date${_utcOffsetMinutesToIso8601Suffix(capturedUtcOffsetMinutes)}';
}

String formatStampInstantIso8601(StampEvent event) =>
    formatInstantIso8601ForExport(
      event.timestamp,
      event.capturedUtcOffsetMinutes,
    );
