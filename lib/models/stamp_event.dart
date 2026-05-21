import 'package:equatable/equatable.dart';
import 'package:nfc_time_tracking/models/stamp_local_time.dart';
import 'package:nfc_time_tracking/utils/semicolon_csv.dart';

enum StampType { clockIn, clockOut }

/// Offset in Minuten relativ zu UTC am Erfassungszeitpunkt (Snapshot).
const int stampMinUtcOffsetMinutes = -840;
const int stampMaxUtcOffsetMinutes = 840;

/// Dedupe-Schlüssel für Synchronisation: gleicher Mitarbeiter + gleicher UTC-Instant.
String stampEventDedupeKey(String employeeId, DateTime timestampUtc) =>
    '${employeeId.trim()}|${timestampUtc.toUtc().microsecondsSinceEpoch}';

class StampEvent extends Equatable {
  const StampEvent({
    required this.employeeId,
    required this.timestamp,
    required this.type,
    this.capturedTimeZoneIana,
    this.capturedUtcOffsetMinutes,
  });

  final String employeeId;
  /// UTC-Instant ([DateTime.isUtc] sollte true sein).
  final DateTime timestamp;
  final StampType type;

  /// IANA-Zeitzonen-ID vom Gerät zum Stempelzeitpunkt; null bei Legacy-Zeilen.
  final String? capturedTimeZoneIana;

  /// UTC-Offset in Minuten zum Stempelzeitpunkt; null bei Legacy-Zeilen.
  final int? capturedUtcOffsetMinutes;

  String toCsvRow() {
    final ts = formatStampInstantIso8601(this);
    final iana = capturedTimeZoneIana ?? '';
    final off = capturedUtcOffsetMinutes != null
        ? '${capturedUtcOffsetMinutes!}'
        : '';
    return encodeSemicolonRow([employeeId, ts, iana, off]);
  }

  factory StampEvent.fromCsvRow(String row) {
    final parts = decodeSemicolonRow(row);
    if (parts.length != 2 && parts.length != 4) {
      throw FormatException('Invalid stamp event csv row: $row');
    }

    final employeeId = parts[0].trim();
    final timestamp = DateTime.parse(parts[1].trim()).toUtc();

    if (parts.length == 2) {
      return StampEvent(
        employeeId: employeeId,
        timestamp: timestamp,
        capturedTimeZoneIana: null,
        capturedUtcOffsetMinutes: null,
        type: StampType.clockIn,
      );
    }

    final ianaRaw = parts[2].trim();
    final offsetRaw = parts[3].trim();

    final iana = ianaRaw.isEmpty ? null : ianaRaw;
    int? offsetMinutes;
    if (offsetRaw.isNotEmpty) {
      offsetMinutes = int.tryParse(offsetRaw);
      if (offsetMinutes == null) {
        throw FormatException('Invalid utcOffsetMinutes in csv row: $row');
      }
      if (offsetMinutes < stampMinUtcOffsetMinutes ||
          offsetMinutes > stampMaxUtcOffsetMinutes) {
        throw FormatException('utcOffsetMinutes out of range in csv row: $row');
      }
    }

    return StampEvent(
      employeeId: employeeId,
      timestamp: timestamp,
      capturedTimeZoneIana: iana,
      capturedUtcOffsetMinutes: offsetMinutes,
      type: StampType.clockIn,
    );
  }

  @override
  List<Object?> get props => [
        employeeId,
        timestamp,
        type,
        capturedTimeZoneIana,
        capturedUtcOffsetMinutes,
      ];
}
