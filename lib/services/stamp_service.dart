import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:nfc_time_tracking/models/stamp_event.dart';
import 'package:nfc_time_tracking/models/stamp_local_time.dart';
import 'package:nfc_time_tracking/repositories/employee_repository.dart';
import 'package:nfc_time_tracking/repositories/stamp_repository.dart';

typedef NowProvider = DateTime Function();
typedef LocalTimeZoneProvider = Future<String> Function();

Future<String> _defaultLocalTimeZone() async =>
    (await FlutterTimezone.getLocalTimezone()).identifier;

class StampService {
  StampService({
    required StampRepository stampRepository,
    required EmployeeRepository employeeRepository,
    NowProvider? now,
    LocalTimeZoneProvider? localTimeZone,
  })  : _stampRepository = stampRepository,
        _employeeRepository = employeeRepository,
        _now = now ?? DateTime.now,
        _localTimeZone = localTimeZone ?? _defaultLocalTimeZone;

  final StampRepository _stampRepository;
  final EmployeeRepository _employeeRepository;
  final NowProvider _now;
  final LocalTimeZoneProvider _localTimeZone;

  Future<String> _resolvedIana() async {
    try {
      return await _localTimeZone();
    } catch (_) {
      return '';
    }
  }

  Future<StampEvent> stamp(String employeeId) async {
    final nowLocal = _now();
    final iana = await _resolvedIana();
    final todaysCount = await _countEmployeeStampsForLocalDay(
      employeeId: employeeId,
      dayLocal: nowLocal,
    );
    final newType = (todaysCount % 2 == 0) ? StampType.clockIn : StampType.clockOut;

    final event = StampEvent(
      employeeId: employeeId,
      timestamp: nowLocal.toUtc(),
      type: newType,
      capturedTimeZoneIana: iana,
      capturedUtcOffsetMinutes: nowLocal.timeZoneOffset.inMinutes,
    );
    await _stampRepository.addStampEvent(event);
    return event;
  }

  /// Trägt fehlende Ausstempelungen für abgeschlossene Kalendertage nach (lokal 23:59:59),
  /// wenn an einem Tag eine ungerade Stempelanzahl vorliegt (Ein ohne Aus).
  Future<void> reconcileEndOfDayClockOuts() async {
    final employees = await _employeeRepository.getAllEmployees();
    if (employees.isEmpty) {
      return;
    }

    final allEvents = await _stampRepository.getAllStampEvents();
    final eventsByEmployeeId = <String, List<StampEvent>>{};
    for (final e in allEvents) {
      eventsByEmployeeId.putIfAbsent(e.employeeId, () => []).add(e);
    }

    final iana = await _resolvedIana();
    final nowLocal = _now();
    final startOfToday = DateTime(nowLocal.year, nowLocal.month, nowLocal.day);

    for (final emp in employees) {
      final events = eventsByEmployeeId[emp.id] ?? const <StampEvent>[];
      final countsByDay = <(int, int, int), int>{};
      for (final e in events) {
        final wall = stampLocalWallClock(e);
        final key = (wall.year, wall.month, wall.day);
        countsByDay[key] = (countsByDay[key] ?? 0) + 1;
      }

      final keysToFix = countsByDay.entries
          .where((entry) {
            final key = entry.key;
            final dayStart = DateTime(key.$1, key.$2, key.$3);
            return dayStart.isBefore(startOfToday) && entry.value.isOdd;
          })
          .map((entry) => entry.key)
          .toList()
        ..sort((a, b) {
          final dA = DateTime(a.$1, a.$2, a.$3);
          final dB = DateTime(b.$1, b.$2, b.$3);
          return dA.compareTo(dB);
        });

      for (final key in keysToFix) {
        final wallEnd = DateTime(key.$1, key.$2, key.$3, 23, 59, 59);
        final event = StampEvent(
          employeeId: emp.id,
          timestamp: wallEnd.toUtc(),
          type: StampType.clockOut,
          capturedTimeZoneIana: iana,
          capturedUtcOffsetMinutes: wallEnd.timeZoneOffset.inMinutes,
        );
        await _stampRepository.addStampEvent(event);
      }
    }
  }

  Future<int> _countEmployeeStampsForLocalDay({
    required String employeeId,
    required DateTime dayLocal,
  }) async {
    final events = await _stampRepository.getStampEventsForEmployee(employeeId);
    return events.where((event) {
      final wall = stampLocalWallClock(event);
      return isSameLocalCalendarDay(wall, dayLocal);
    }).length;
  }
}
