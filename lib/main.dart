import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nfc_time_tracking/blocs/stamp_bloc.dart';
import 'package:nfc_time_tracking/blocs/stamp_event.dart';
import 'package:nfc_time_tracking/di.dart';
import 'package:nfc_time_tracking/repositories/employee_repository.dart';
import 'package:nfc_time_tracking/screens/scan_screen.dart';
import 'package:nfc_time_tracking/services/lan_http_server_service.dart';
import 'package:nfc_time_tracking/services/stamp_service.dart';

Future<void> _reconcileEndOfDayStampOuts() async {
  try {
    await getIt<StampService>().reconcileEndOfDayClockOuts();
  } catch (e, st) {
    debugPrint('Automatisches Ausstempeln (Nachholen) fehlgeschlagen: $e');
    assert(() {
      debugPrintStack(stackTrace: st);
      return true;
    }());
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await configureDependencies();
  await _reconcileEndOfDayStampOuts();
  try {
    await getIt<LanHttpServerService>().start();
  } catch (e, st) {
    debugPrint('LAN-API konnte nicht automatisch gestartet werden: $e');
    assert(() {
      debugPrintStack(stackTrace: st);
      return true;
    }());
  }
  runApp(const NfcTimeTrackingApp());
}

class NfcTimeTrackingApp extends StatelessWidget {
  const NfcTimeTrackingApp({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider<StampBloc>(
      create: (_) => getIt<StampBloc>(),
      child: _AppLifecycleAdminDeadline(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'NFC Zeiterfassung',
          themeMode: ThemeMode.dark,
          darkTheme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.dark,
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.blueGrey,
              brightness: Brightness.dark,
            ).copyWith(
              surface: Colors.black,
            ),
            scaffoldBackgroundColor: Colors.black,
            canvasColor: Colors.black,
            dialogTheme: const DialogThemeData(backgroundColor: Colors.black),
            appBarTheme: const AppBarTheme(
              backgroundColor: Colors.black,
              foregroundColor: Colors.white,
              surfaceTintColor: Colors.transparent,
            ),
            iconTheme: const IconThemeData(color: Colors.white),
            textTheme: GoogleFonts.interTextTheme(ThemeData.dark().textTheme)
                .apply(bodyColor: Colors.white, displayColor: Colors.white),
          ),
          home: ScanScreen(
            loadEmployees: () => getIt<EmployeeRepository>().getAllEmployees(),
          ),
        ),
      ),
    );
  }
}

class _AppLifecycleAdminDeadline extends StatefulWidget {
  const _AppLifecycleAdminDeadline({required this.child});

  final Widget child;

  @override
  State<_AppLifecycleAdminDeadline> createState() =>
      _AppLifecycleAdminDeadlineState();
}

class _AppLifecycleAdminDeadlineState extends State<_AppLifecycleAdminDeadline>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_reconcileEndOfDayStampOuts());
      context.read<StampBloc>().add(const CheckAdminAutoLockDeadline());
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
