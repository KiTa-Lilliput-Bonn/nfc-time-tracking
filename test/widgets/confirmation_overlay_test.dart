import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_time_tracking/models/employee.dart';
import 'package:nfc_time_tracking/models/stamp_event.dart';
import 'package:nfc_time_tracking/widgets/confirmation_overlay.dart';

void main() {
  testWidgets('shows employee name, operation and time', (tester) async {
    final event = StampEvent(
      employeeId: 'emp-001',
      timestamp: DateTime.parse('2026-03-08T08:15:00Z'),
      type: StampType.clockIn,
      capturedTimeZoneIana: 'Etc/UTC',
      capturedUtcOffsetMinutes: 0,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ConfirmationOverlay(
            employee: const Employee(
              id: 'emp-001',
              name: 'Max Mustermann',
              nfcTagId: '04:A2:F3:B1',
            ),
            stampEvent: event,
          ),
        ),
      ),
    );

    expect(find.text('Max Mustermann eingestempelt um'), findsOneWidget);
    expect(find.text('08:15 Uhr'), findsOneWidget);
  });
}
