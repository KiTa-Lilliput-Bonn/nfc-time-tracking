import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nfc_time_tracking/blocs/stamp_bloc.dart';
import 'package:nfc_time_tracking/blocs/stamp_state.dart';
import 'package:nfc_time_tracking/screens/scan_screen.dart';
import 'package:nfc_time_tracking/services/csv_export_service.dart';
import 'package:nfc_time_tracking/services/storage_config_service.dart';

class _MockStampBloc extends Mock implements StampBloc {}

class _MockCsvExport extends Mock implements CsvExportService {}

void main() {
  late _MockStampBloc bloc;
  late _MockCsvExport csvExport;

  setUp(() {
    bloc = _MockStampBloc();
    csvExport = _MockCsvExport();
    when(() => bloc.stream).thenAnswer((_) => const Stream<StampState>.empty());
    when(() => bloc.initialize()).thenAnswer((_) async {});
    when(() => csvExport.shareStampsCsv()).thenAnswer((_) async {});
    when(() => csvExport.shareEmployeesCsv()).thenAnswer((_) async {});
    when(() => csvExport.shareBothCsv()).thenAnswer((_) async {});
  });

  testWidgets('admin export button opens dialog with export actions', (tester) async {
    when(() => bloc.state).thenReturn(
      const StampIdle(adminModeEnabled: true, adminTagConfigured: true),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<StampBloc>.value(
          value: bloc,
          child: ScanScreen(
            csvExportService: csvExport,
            storageConfigService: const StorageConfigService(
              stampsFilePath: '/tmp/stamps.csv',
              usersFilePath: '/tmp/employees.csv',
            ),
            loadEmployees: () async => [],
          ),
        ),
      ),
    );

    await tester.tap(find.byIcon(Icons.file_download_outlined));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Admin: CSV-Export'), findsOneWidget);
    expect(find.textContaining('Stempel (CSV) exportieren'), findsOneWidget);
    expect(find.textContaining('Mitarbeiter (CSV) exportieren'), findsOneWidget);
    expect(find.textContaining('Beide CSV exportieren'), findsOneWidget);

    await tester.tap(find.text('Stempel (CSV) exportieren'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    verify(() => csvExport.shareStampsCsv()).called(1);
  });
}
