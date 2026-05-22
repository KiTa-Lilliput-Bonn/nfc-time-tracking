import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:nfc_time_tracking/blocs/stamp_bloc.dart';
import 'package:nfc_time_tracking/blocs/stamp_event.dart';
import 'package:nfc_time_tracking/blocs/stamp_state.dart';
import 'package:nfc_time_tracking/di.dart';
import 'package:nfc_time_tracking/models/employee.dart';
import 'package:nfc_time_tracking/repositories/employee_repository.dart';
import 'package:nfc_time_tracking/services/csv_export_service.dart';
import 'package:nfc_time_tracking/services/storage_config_service.dart';
import 'package:nfc_time_tracking/screens/admin_pin_settings_dialog.dart';
import 'package:nfc_time_tracking/screens/lan_api_admin_dialog.dart';
import 'package:nfc_time_tracking/widgets/admin_pin_entry_dialog.dart';
import 'package:nfc_time_tracking/widgets/admin_pin_unlock_trigger.dart';
import 'package:nfc_time_tracking/widgets/confirmation_overlay.dart';
import 'package:nfc_time_tracking/widgets/manual_select_dialog.dart';
import 'package:nfc_time_tracking/widgets/scan_prompt.dart';

class ScanScreen extends StatefulWidget {
  const ScanScreen({
    super.key,
    this.loadEmployees,
    this.csvExportService,
    this.storageConfigService,
  });

  final Future<List<Employee>> Function()? loadEmployees;
  final CsvExportService? csvExportService;
  final StorageConfigService? storageConfigService;

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  StorageConfigService get _storageConfigService {
    return widget.storageConfigService ?? getIt<StorageConfigService>();
  }

  CsvExportService get _csvExportService {
    return widget.csvExportService ?? getIt<CsvExportService>();
  }

  Future<void> _openAdminDataDialog(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (_) {
        return _AdminDataDialog(
          csvExport: _csvExportService,
          storagePaths: _storageConfigService,
        );
      },
    );
  }

  Future<void> _openLanApiSettings(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (_) => const LanApiAdminDialog(),
    );
  }

  Future<void> _openAdminPinUnlockDialog(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (_) => const AdminPinEntryDialog(),
    );
  }

  Future<void> _openAdminPinSettings(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (_) => const AdminPinSettingsDialog(),
    );
  }

  @override
  void initState() {
    super.initState();
    context.read<StampBloc>().initialize();
  }

  Future<void> _openManualDialog(BuildContext context) async {
    final bloc = context.read<StampBloc>();
    final loader = widget.loadEmployees;
    if (loader == null) return;
    final employees = await loader();

    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) {
        return ManualSelectDialog(
          employees: employees,
          onSelected: (employee) {
            Navigator.of(context).pop();
            bloc.add(ManualStamp(employee.id));
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: BlocBuilder<StampBloc, StampState>(
            builder: (context, state) {
              final idle = state is StampIdle ? state : null;
              final isAdminUnlocked = idle?.adminModeEnabled ?? false;
              final adminTagConfigured = idle?.adminTagConfigured ?? false;
              final adminEnrollmentActive = idle?.adminEnrollmentActive ?? false;
              final adminPinConfigured = idle?.adminPinConfigured ?? false;
              return Stack(
                fit: StackFit.expand,
                children: [
                  Center(child: _buildBodyForState(state)),
                  Positioned(
                    top: 0,
                    left: 0,
                    child: AdminPinUnlockTrigger(
                      visible: !isAdminUnlocked &&
                          adminTagConfigured &&
                          adminPinConfigured &&
                          !adminEnrollmentActive,
                      onTap: () => _openAdminPinUnlockDialog(context),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    right: 0,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isAdminUnlocked)
                          IconButton(
                            onPressed: () =>
                                context.read<StampBloc>().add(const LockAdmin()),
                            icon: const Icon(Icons.lock),
                            tooltip: 'Admin sperren',
                          )
                        else if (idle != null &&
                            !adminTagConfigured &&
                            !adminEnrollmentActive)
                          TextButton.icon(
                            onPressed: () => context
                                .read<StampBloc>()
                                .add(const RequestAdminEnrollment()),
                            icon: const Icon(Icons.admin_panel_settings),
                            label: const Text('Admin einrichten'),
                          ),
                        if (isAdminUnlocked)
                          IconButton(
                            onPressed: () => _openAdminDataDialog(context),
                            icon: const Icon(Icons.file_download_outlined),
                            tooltip: 'Admin: CSV-Export',
                          ),
                        if (isAdminUnlocked)
                          IconButton(
                            onPressed: () => _openLanApiSettings(context),
                            icon: const Icon(Icons.wifi_tethering),
                            tooltip: 'LAN-API',
                          ),
                        if (isAdminUnlocked)
                          IconButton(
                            onPressed: () => _openAdminPinSettings(context),
                            icon: const Icon(Icons.pin_outlined),
                            tooltip: 'Admin-PIN',
                          ),
                      ],
                    ),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: FilledButton.icon(
                      onPressed: () => _openManualDialog(context),
                      icon: const Icon(Icons.person_search),
                      label: const Text('Manuell stempeln'),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildBodyForState(StampState state) {
    if (state is StampProcessing) {
      return const CircularProgressIndicator();
    }
    if (state is StampSuccess) {
      return ConfirmationOverlay(
        employee: state.employee,
        stampEvent: state.stampEvent,
      );
    }
    if (state is StampError) {
      final uid = state.unknownTagUid;
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.red.shade100,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.red.shade300),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              state.message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            if (uid != null) ...[
              const SizedBox(height: 12),
              Text(
                'Tag-UID',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Colors.red.shade900,
                ),
              ),
              const SizedBox(height: 4),
              SelectableText(
                uid,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w600,
                  color: Colors.red.shade900,
                ),
              ),
            ],
          ],
        ),
      );
    }
    if (state is StampIdle) {
      if (state.adminEnrollmentActive) {
        return const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'Admin-Setup: Bitte Admin-Tag jetzt scannen.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
        );
      }
      return ScanPrompt(nfcAvailable: state.nfcAvailable);
    }
    return const SizedBox.shrink();
  }
}

class _AdminDataDialog extends StatefulWidget {
  const _AdminDataDialog({
    required this.csvExport,
    required this.storagePaths,
  });

  final CsvExportService csvExport;
  final StorageConfigService storagePaths;

  @override
  State<_AdminDataDialog> createState() => _AdminDataDialogState();
}

class _AdminDataDialogState extends State<_AdminDataDialog> {
  bool _busy = false;

  Future<void> _runExport(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) Navigator.of(context).pop();
    } on StateError catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Export fehlgeschlagen.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Admin: CSV-Export'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Stempel- und Mitarbeiterdaten werden im internen App-Speicher '
              'gesichert. Über die Schaltflächen öffnen Sie den Teilen-Dialog '
              '(z. B. Speichern unter, Drive, E-Mail).',
            ),
            const SizedBox(height: 12),
            Text(
              'Stempel:\n${widget.storagePaths.stampsFilePath}',
              style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
            ),
            const SizedBox(height: 8),
            Text(
              'Mitarbeiter:\n${widget.storagePaths.usersFilePath}',
              style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
            ),
            const SizedBox(height: 16),
            FilledButton.tonal(
              onPressed: _busy
                  ? null
                  : () => _runExport(widget.csvExport.shareStampsCsv),
              child: Text(_busy ? '…' : 'Stempel (CSV) exportieren'),
            ),
            const SizedBox(height: 8),
            FilledButton.tonal(
              onPressed: _busy
                  ? null
                  : () => _runExport(widget.csvExport.shareEmployeesCsv),
              child: Text(_busy ? '…' : 'Mitarbeiter (CSV) exportieren'),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _busy
                  ? null
                  : () => _runExport(widget.csvExport.shareBothCsv),
              child: Text(_busy ? '…' : 'Beide CSV exportieren'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Schließen'),
        ),
      ],
    );
  }
}

Future<List<Employee>> defaultEmployeeLoader(
  EmployeeRepository employeeRepository,
) {
  return employeeRepository.getAllEmployees();
}
