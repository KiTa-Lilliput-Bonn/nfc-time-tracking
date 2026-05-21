import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_time_tracking/models/employee.dart';
import 'package:nfc_time_tracking/widgets/manual_select_dialog.dart';

void main() {
  testWidgets('shows employees and returns selected one', (tester) async {
    Employee? selected;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ManualSelectDialog(
            employees: const [
              Employee(id: 'emp-001', name: 'Max Mustermann', nfcTagId: 'A'),
              Employee(id: 'emp-002', name: 'Erika Musterfrau', nfcTagId: 'B'),
            ],
            onSelected: (employee) => selected = employee,
          ),
        ),
      ),
    );

    expect(find.text('Max Mustermann'), findsOneWidget);
    expect(find.text('Erika Musterfrau'), findsOneWidget);

    final erikaTop = tester.getTopLeft(find.text('Erika Musterfrau')).dy;
    final maxTop = tester.getTopLeft(find.text('Max Mustermann')).dy;
    expect(erikaTop, lessThan(maxTop));

    await tester.tap(find.text('Erika Musterfrau'));
    await tester.pump();

    expect(selected, isNull);
    await tester.tap(find.text('Jetzt stempeln'));
    await tester.pump();

    expect(selected?.id, 'emp-002');
  });

  testWidgets('confirmation back returns to list without stamping',
      (tester) async {
    Employee? selected;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ManualSelectDialog(
            employees: const [
              Employee(id: 'emp-001', name: 'Max Mustermann', nfcTagId: 'A'),
            ],
            onSelected: (employee) => selected = employee,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Max Mustermann'));
    await tester.pump();

    expect(find.text('Jetzt stempeln'), findsOneWidget);
    await tester.tap(find.text('Zurück'));
    await tester.pump();

    expect(selected, isNull);
    expect(find.text('Suche...'), findsOneWidget);
    await tester.tap(find.text('Max Mustermann'));
    await tester.pump();
    await tester.tap(find.text('Jetzt stempeln'));
    await tester.pump();
    expect(selected?.id, 'emp-001');
  });

  testWidgets('filters employees by search query', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ManualSelectDialog(
            employees: const [
              Employee(id: 'emp-001', name: 'Max Mustermann', nfcTagId: 'A'),
              Employee(id: 'emp-002', name: 'Erika Musterfrau', nfcTagId: 'B'),
            ],
            onSelected: (_) {},
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'Erika');
    await tester.pump();

    expect(find.text('Erika Musterfrau'), findsOneWidget);
    expect(find.text('Max Mustermann'), findsNothing);
  });
}
