import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nfc_time_tracking/blocs/stamp_bloc.dart';
import 'package:nfc_time_tracking/screens/admin_pin_settings_dialog.dart';
import 'package:nfc_time_tracking/services/admin_pin_brute_force_guard.dart';
import 'package:nfc_time_tracking/services/admin_pin_service.dart';
import 'package:nfc_time_tracking/services/secure_string_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockStampBloc extends Mock implements StampBloc {}

void main() {
  late _MockStampBloc bloc;
  late AdminPinService pinService;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    pinService = AdminPinService(
      preferences: prefs,
      secureStore: InMemorySecureStringStore(),
      bruteForceGuard: AdminPinBruteForceGuard(preferences: prefs),
      random: Random(7),
    );
    await pinService.ensureLoaded();

    bloc = _MockStampBloc();
    when(() => bloc.stream).thenAnswer((_) => const Stream.empty());
  });

  testWidgets('shows setup form when pin is not configured', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<StampBloc>.value(
          value: bloc,
          child: Builder(
            builder: (context) {
              return Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () {
                      showDialog<void>(
                        context: context,
                        builder: (_) => AdminPinSettingsDialog(
                          adminPinService: pinService,
                        ),
                      );
                    },
                    child: const Text('Öffnen'),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Öffnen'));
    await tester.pumpAndSettle();

    expect(find.text('Einrichten'), findsOneWidget);
    expect(find.byKey(const Key('admin_pin_new')), findsOneWidget);
    expect(find.byKey(const Key('admin_pin_confirm')), findsOneWidget);
  });

}
