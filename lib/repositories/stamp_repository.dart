import 'package:nfc_time_tracking/models/stamp_event.dart';

abstract class StampRepository {
  Future<void> addStampEvent(StampEvent event);

  /// Legt Stempel an, die unter [stampEventDedupeKey] noch nicht existieren.
  /// Gibt die Anzahl neu angefügter Zeilen zurück.
  Future<int> addStampEventsIfAbsent(List<StampEvent> events);

  Future<List<StampEvent>> getStampEventsForEmployee(String employeeId);
  Future<StampEvent?> getLastStampEvent(String employeeId);
  Future<List<StampEvent>> getAllStampEvents();
}
