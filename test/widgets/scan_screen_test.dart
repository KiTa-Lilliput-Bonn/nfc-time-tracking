import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nfc_time_tracking/blocs/stamp_bloc.dart';
import 'package:nfc_time_tracking/blocs/stamp_state.dart';
import 'package:nfc_time_tracking/models/employee.dart';
import 'package:nfc_time_tracking/models/stamp_event.dart';
import 'package:nfc_time_tracking/screens/scan_screen.dart';

class _MockStampBloc extends Mock implements StampBloc {}

void main() {
  late _MockStampBloc bloc;

  setUp(() {
    bloc = _MockStampBloc();
    when(() => bloc.stream).thenAnswer((_) => const Stream<StampState>.empty());
    when(() => bloc.initialize()).thenAnswer((_) async {});
  });

  testWidgets('shows scan prompt in idle state', (tester) async {
    when(() => bloc.state).thenReturn(const StampIdle());

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<StampBloc>.value(
          value: bloc,
          child: const ScanScreen(),
        ),
      ),
    );

    expect(find.text('Bitte NFC-Tag auf der Rückseite platzieren'), findsOneWidget);
    expect(find.text('Manuell stempeln'), findsOneWidget);
  });

  testWidgets('shows loading indicator in processing state', (tester) async {
    when(() => bloc.state).thenReturn(const StampProcessing());

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<StampBloc>.value(
          value: bloc,
          child: const ScanScreen(),
        ),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('shows confirmation overlay in success state', (tester) async {
    when(() => bloc.state).thenReturn(
      StampSuccess(
        employee: const Employee(
          id: 'emp-001',
          name: 'Max Mustermann',
          nfcTagId: 'A',
        ),
        stampEvent: StampEvent(
          employeeId: 'emp-001',
          timestamp: DateTime.parse('2026-03-08T08:00:00Z'),
          type: StampType.clockIn,
        ),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<StampBloc>.value(
          value: bloc,
          child: const ScanScreen(),
        ),
      ),
    );

    expect(find.textContaining('Max Mustermann'), findsOneWidget);
    expect(find.textContaining('eingestempelt'), findsOneWidget);
  });

  testWidgets('shows error message in error state', (tester) async {
    when(() => bloc.state).thenReturn(const StampError('Unbekannter NFC-Tag.'));

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<StampBloc>.value(
          value: bloc,
          child: const ScanScreen(),
        ),
      ),
    );

    expect(find.text('Unbekannter NFC-Tag.'), findsOneWidget);
  });

  testWidgets('shows unknown tag UID when provided', (tester) async {
    when(() => bloc.state).thenReturn(
      const StampError('Unbekannter NFC-Tag.', unknownTagUid: '04:A2:F3:B1'),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<StampBloc>.value(
          value: bloc,
          child: const ScanScreen(),
        ),
      ),
    );

    expect(find.text('Tag-UID'), findsOneWidget);
    expect(find.text('04:A2:F3:B1'), findsOneWidget);
  });

  testWidgets('shows admin settings button when admin mode is enabled', (tester) async {
    when(() => bloc.state).thenReturn(
      const StampIdle(adminModeEnabled: true, adminTagConfigured: true),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<StampBloc>.value(
          value: bloc,
          child: const ScanScreen(),
        ),
      ),
    );

    expect(find.byIcon(Icons.file_download_outlined), findsOneWidget);
    expect(find.byIcon(Icons.pin_outlined), findsOneWidget);
  });

  testWidgets('shows admin pin trigger when locked with pin configured', (tester) async {
    when(() => bloc.state).thenReturn(
      const StampIdle(
        adminTagConfigured: true,
        adminPinConfigured: true,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<StampBloc>.value(
          value: bloc,
          child: const ScanScreen(),
        ),
      ),
    );

    expect(find.bySemanticsLabel('Admin-PIN'), findsOneWidget);
  });

  testWidgets('hides admin pin trigger when admin unlocked', (tester) async {
    when(() => bloc.state).thenReturn(
      const StampIdle(
        adminModeEnabled: true,
        adminTagConfigured: true,
        adminPinConfigured: true,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<StampBloc>.value(
          value: bloc,
          child: const ScanScreen(),
        ),
      ),
    );

    expect(find.bySemanticsLabel('Admin-PIN'), findsNothing);
  });
}
