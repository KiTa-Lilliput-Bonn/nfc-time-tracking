import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nfc_time_tracking/models/employee.dart';

class ManualSelectDialog extends StatefulWidget {
  const ManualSelectDialog({
    super.key,
    required this.employees,
    required this.onSelected,
  });

  final List<Employee> employees;
  final ValueChanged<Employee> onSelected;

  @override
  State<ManualSelectDialog> createState() => _ManualSelectDialogState();
}

class _ManualSelectDialogState extends State<ManualSelectDialog> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  Employee? _pendingEmployee;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onEmployeeRowTapped(Employee employee) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _pendingEmployee = employee);
  }

  void _onConfirmStamp() {
    final employee = _pendingEmployee;
    if (employee == null) return;
    widget.onSelected(employee);
  }

  void _onCancelConfirm() {
    setState(() => _pendingEmployee = null);
  }

  @override
  Widget build(BuildContext context) {
    final filtered = widget.employees.where((employee) {
      final q = _query.trim().toLowerCase();
      if (q.isEmpty) return true;
      return employee.name.toLowerCase().contains(q);
    }).toList()
      ..sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );

    // Lokales helles Theme: Die App läuft im Dark-Mode mit weißer Schrift;
    // dieses Sheet hat einen weißen Hintergrund und braucht dunkle Typografie.
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;

    return Theme(
      data: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blueGrey,
          brightness: Brightness.light,
        ),
        textTheme: GoogleFonts.interTextTheme(ThemeData.light().textTheme),
      ),
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        padding: EdgeInsets.only(bottom: keyboardInset),
        child: Material(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 48,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: Colors.black26,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  if (_pendingEmployee == null) ...[
                    TextField(
                      controller: _searchController,
                      onChanged: (value) => setState(() => _query = value),
                      style: const TextStyle(
                        color: Color(0xFF1C1B1F),
                        fontSize: 16,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Suche...',
                        labelStyle: TextStyle(color: Color(0xFF49454F)),
                        floatingLabelStyle: TextStyle(color: Color(0xFF1C1B1F)),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Flexible(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final employee = filtered[index];
                          return ListTile(
                            title: Text(
                              employee.name,
                              style: const TextStyle(
                                color: Color(0xFF1C1B1F),
                                fontWeight: FontWeight.w600,
                                fontSize: 16,
                              ),
                            ),
                            onTap: () => _onEmployeeRowTapped(employee),
                          );
                        },
                      ),
                    ),
                  ] else
                    _ConfirmStampPanel(
                      employee: _pendingEmployee!,
                      onConfirm: _onConfirmStamp,
                      onBack: _onCancelConfirm,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ConfirmStampPanel extends StatelessWidget {
  const _ConfirmStampPanel({
    required this.employee,
    required this.onConfirm,
    required this.onBack,
  });

  final Employee employee;
  final VoidCallback onConfirm;
  final VoidCallback onBack;

  static const double _buttonMinHeight = 56;

  @override
  Widget build(BuildContext context) {
    final primaryStyle = FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(_buttonMinHeight),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
      textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
    );
    final secondaryStyle = OutlinedButton.styleFrom(
      minimumSize: const Size.fromHeight(_buttonMinHeight),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
      textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
    );

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Stempeln bestätigen',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: Colors.blueGrey.shade800,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            employee.name,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: Color(0xFF1C1B1F),
              height: 1.25,
            ),
          ),
          const SizedBox(height: 28),
          FilledButton(
            style: primaryStyle,
            onPressed: onConfirm,
            child: const Text('Jetzt stempeln'),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            style: secondaryStyle,
            onPressed: onBack,
            child: const Text('Zurück'),
          ),
        ],
      ),
    );
  }
}
