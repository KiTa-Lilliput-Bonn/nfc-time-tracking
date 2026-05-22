import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:nfc_time_tracking/blocs/stamp_bloc.dart';
import 'package:nfc_time_tracking/blocs/stamp_event.dart';
import 'package:nfc_time_tracking/di.dart';
import 'package:nfc_time_tracking/services/admin_pin_service.dart';

class AdminPinSettingsDialog extends StatefulWidget {
  const AdminPinSettingsDialog({
    super.key,
    this.adminPinService,
  });

  final AdminPinService? adminPinService;

  @override
  State<AdminPinSettingsDialog> createState() => _AdminPinSettingsDialogState();
}

class _AdminPinSettingsDialogState extends State<AdminPinSettingsDialog> {
  AdminPinService get _pinService =>
      widget.adminPinService ?? getIt<AdminPinService>();

  final _currentController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _loaded = false;
  bool _pinConfigured = false;
  bool _saving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await _pinService.ensureLoaded();
    if (!mounted) return;
    setState(() {
      _loaded = true;
      _pinConfigured = _pinService.isPinConfigured;
    });
  }

  @override
  void dispose() {
    _currentController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final newPin = _newController.text;
    final confirm = _confirmController.text;
    if (newPin != confirm) {
      setState(
        () => _errorMessage = 'PIN und Bestätigung stimmen nicht überein.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _errorMessage = null;
    });
    try {
      if (_pinConfigured) {
        await _pinService.changePin(
          currentPin: _currentController.text,
          newPin: newPin,
        );
      } else {
        await _pinService.setPin(newPin);
      }
      if (!mounted) return;
      context.read<StampBloc>().add(const RefreshAdminPinStatus());
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _pinConfigured ? 'Admin-PIN geändert.' : 'Admin-PIN eingerichtet.',
          ),
        ),
      );
    } on ArgumentError catch (e) {
      setState(() {
        _saving = false;
        _errorMessage = e.message;
      });
    } on StateError catch (e) {
      setState(() {
        _saving = false;
        _errorMessage = e.message;
      });
    } catch (_) {
      setState(() {
        _saving = false;
        _errorMessage = 'Speichern fehlgeschlagen.';
      });
    }
  }

  Widget _pinField({
    required TextEditingController controller,
    required String label,
    Key? fieldKey,
  }) {
    return TextField(
      key: fieldKey,
      controller: controller,
      enabled: !_saving,
      keyboardType: TextInputType.number,
      obscureText: true,
      maxLength: 6,
      decoration: InputDecoration(
        labelText: label,
        counterText: '',
        border: const OutlineInputBorder(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Admin-PIN'),
      content: !_loaded
          ? const SizedBox(
              height: 48,
              child: Center(child: CircularProgressIndicator()),
            )
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_pinConfigured) ...[
                    _pinField(
                      fieldKey: const Key('admin_pin_current'),
                      controller: _currentController,
                      label: 'Aktuelle PIN',
                    ),
                    const SizedBox(height: 12),
                  ],
                  _pinField(
                    fieldKey: const Key('admin_pin_new'),
                    controller: _newController,
                    label: 'Neue PIN',
                  ),
                  const SizedBox(height: 12),
                  _pinField(
                    fieldKey: const Key('admin_pin_confirm'),
                    controller: _confirmController,
                    label: 'PIN bestätigen',
                  ),
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _errorMessage!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: !_loaded || _saving ? null : _save,
          child: Text(_pinConfigured ? 'Ändern' : 'Einrichten'),
        ),
      ],
    );
  }
}
