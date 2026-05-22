import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:nfc_time_tracking/blocs/stamp_bloc.dart';
import 'package:nfc_time_tracking/blocs/stamp_event.dart';
import 'package:nfc_time_tracking/blocs/stamp_state.dart';

/// Dialog zur Eingabe der 6-stelligen Admin-PIN.
class AdminPinEntryDialog extends StatefulWidget {
  const AdminPinEntryDialog({super.key});

  @override
  State<AdminPinEntryDialog> createState() => _AdminPinEntryDialogState();
}

class _AdminPinEntryDialogState extends State<AdminPinEntryDialog> {
  final _controller = TextEditingController();
  String? _errorMessage;
  bool _submitting = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    final digits = value.replaceAll(RegExp(r'\D'), '');
    if (digits != value) {
      _controller.value = TextEditingValue(
        text: digits,
        selection: TextSelection.collapsed(offset: digits.length),
      );
    }
    if (digits.length == 6 && !_submitting) {
      _submit(digits);
    }
  }

  void _submit(String pin) {
    setState(() {
      _submitting = true;
      _errorMessage = null;
    });
    context.read<StampBloc>().add(UnlockAdminWithPin(pin));
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<StampBloc, StampState>(
      listenWhen: (_, curr) => curr is StampError,
      listener: (context, state) {
        if (state is StampError) {
          if (state.message.contains('Admin-Modus aktiviert')) {
            Navigator.of(context).pop();
            return;
          }
          setState(() {
            _submitting = false;
            _errorMessage = state.message;
            _controller.clear();
          });
        }
      },
      child: AlertDialog(
        title: const Text('Admin-PIN'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('6-stellige PIN eingeben'),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              autofocus: true,
              enabled: !_submitting,
              keyboardType: TextInputType.number,
              obscureText: true,
              maxLength: 6,
              onChanged: _onChanged,
              decoration: const InputDecoration(
                counterText: '',
                border: OutlineInputBorder(),
              ),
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
        actions: [
          TextButton(
            onPressed: _submitting ? null : () => Navigator.of(context).pop(),
            child: const Text('Abbrechen'),
          ),
        ],
      ),
    );
  }
}
