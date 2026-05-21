import 'package:flutter/material.dart';
import 'package:nfc_time_tracking/di.dart';
import 'package:nfc_time_tracking/models/device_pair_qr_payload.dart';
import 'package:nfc_time_tracking/screens/lan_api_qr_scan_screen.dart';
import 'package:nfc_time_tracking/services/api_pairing_config_service.dart';
import 'package:nfc_time_tracking/services/central_server_pairing_service.dart';
import 'package:nfc_time_tracking/services/lan_http_server_service.dart';
import 'package:nfc_time_tracking/services/lan_network_info_service.dart';

class LanApiAdminDialog extends StatefulWidget {
  const LanApiAdminDialog({super.key});

  @override
  State<LanApiAdminDialog> createState() => _LanApiAdminDialogState();
}

class _LanApiAdminDialogState extends State<LanApiAdminDialog> {
  late final TextEditingController _portController;
  final LanHttpServerService _server = getIt<LanHttpServerService>();
  final ApiPairingConfigService _pairing = getIt<ApiPairingConfigService>();
  final CentralServerPairingService _centralPairing = getIt<CentralServerPairingService>();
  final LanNetworkInfoService _netInfo = LanNetworkInfoService();

  String? _message;
  bool _busy = false;
  List<ApiPairedClient> _clients = const [];
  List<String> _ips = const [];

  @override
  void initState() {
    super.initState();
    _portController = TextEditingController(text: '8787');
    _reload();
  }

  @override
  void dispose() {
    _portController.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final clients = await _pairing.listClients();
    final ips = await _netInfo.getLanAddresses();
    if (!mounted) return;
    setState(() {
      _clients = clients;
      _ips = ips.map((a) => a.address).toList(growable: false);
    });
  }

  int _parsePort() {
    final raw = _portController.text.trim();
    final port = int.tryParse(raw);
    if (port == null || port < 1 || port > 65535) {
      throw ArgumentError('Ungültiger Port.');
    }
    return port;
  }

  Future<void> _startStop() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (_server.isRunning) {
        await _server.stop();
      } else {
        final port = _parsePort();
        await _server.start(port: port);
      }
      await _reload();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _message = e is ArgumentError ? (e.message?.toString() ?? 'Fehler') : 'Fehler beim Start/Stopp.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<void> _ensureLanServerRunning() async {
    if (_server.isRunning) return;
    final port = _parsePort();
    await _server.start(port: port);
  }

  Future<void> _scanAndPairWithCentralServer() async {
    if (_busy) return;
    final qr = await Navigator.of(context).push<DevicePairQrPayload>(
      MaterialPageRoute(builder: (_) => const LanApiQrScanScreen()),
    );
    if (!mounted || qr == null) return;

    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await _ensureLanServerRunning();
      if (!_server.isRunning) {
        throw ArgumentError('LAN-API konnte nicht gestartet werden.');
      }

      final ips = await _netInfo.getLanAddresses();
      if (ips.isEmpty) {
        throw ArgumentError(
          'LAN-IP nicht ermittelt. Bitte WLAN prüfen — der Zentralserver braucht die Geräte-IP.',
        );
      }
      final lanHost = ips.first.address;
      final lanPort = _server.boundPort ?? _parsePort();

      final result = await _centralPairing.registerWithServer(
        qr: qr,
        lanHost: lanHost,
        lanPort: lanPort,
      );

      await _pairing.upsertClient(
        id: result.clientId,
        secret: result.secret,
        label: result.label.isNotEmpty ? result.label : qr.label,
      );
      await _reload();
      if (!mounted) return;
      final displayLabel = result.label.isNotEmpty
          ? result.label
          : (qr.label.isNotEmpty ? qr.label : result.clientId);
      setState(() {
        _message = 'Mit Zentralserver verbunden: $displayLabel';
      });
    } on CentralServerPairingException catch (e) {
      if (!mounted) return;
      setState(() {
        _message = 'Fehler: ${e.message}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _message = e is ArgumentError
            ? (e.message?.toString() ?? 'Fehler')
            : 'Verbindung zum Zentralserver fehlgeschlagen.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<void> _confirmAndDeleteClient(ApiPairedClient client) async {
    if (_busy) return;
    final label = client.label.isEmpty ? client.id : client.label;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Client löschen?'),
        content: Text(
          '„$label“ wird dauerhaft aus der Liste entfernt. '
          'Der Zugriff mit dem bisherigen Secret entfällt.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Löschen'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;

    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await _pairing.deleteClient(client.id);
      await _reload();
      if (!mounted) return;
      setState(() {
        _message = 'Client gelöscht.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isRunning = _server.isRunning;
    final port = _server.boundPort ?? int.tryParse(_portController.text.trim());
    final ips = _ips;
    final message = _message;

    return AlertDialog(
      scrollable: true,
      title: const Text('Admin: LAN-API'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _portController,
                  enabled: !_busy && !isRunning,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Port',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              FilledButton(
                onPressed: _busy ? null : _startStop,
                child: Text(isRunning ? 'Stop' : 'Start'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            isRunning ? 'Status: läuft' : 'Status: aus',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: isRunning ? Colors.green.shade700 : Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 6),
          if (isRunning && port != null) ...[
            if (ips.isEmpty)
              const Text('IP nicht ermittelt. Bitte in den WLAN-Einstellungen nachsehen.')
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Erreichbar unter:'),
                  const SizedBox(height: 4),
                  for (final ip in ips) Text('http://$ip:$port/'),
                ],
              ),
          ],
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy ? null : _scanAndPairWithCentralServer,
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('Zentralserver per QR verbinden'),
          ),
          const SizedBox(height: 12),
          const Text('Clients', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          if (_clients.isEmpty)
            const Text('Noch keine Clients gepairt.')
          else
            Column(
              children: [
                for (final c in _clients)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(c.label.isEmpty ? c.id : c.label),
                    subtitle: Text(
                      c.isRevoked ? 'gesperrt' : 'aktiv',
                      style: TextStyle(color: c.isRevoked ? Colors.red.shade700 : Colors.green.shade700),
                    ),
                    trailing: TextButton(
                      onPressed: _busy ? null : () => _confirmAndDeleteClient(c),
                      child: const Text('Löschen'),
                    ),
                  ),
              ],
            ),
          if (message != null) ...[
            const SizedBox(height: 8),
            Text(
              message,
              style: TextStyle(
                color: message.contains('Fehler') ? Colors.red.shade700 : Colors.green.shade700,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Schließen'),
        ),
      ],
    );
  }
}
