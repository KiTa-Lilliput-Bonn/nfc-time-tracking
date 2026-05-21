import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:nfc_time_tracking/models/device_pair_qr_payload.dart';
import 'package:permission_handler/permission_handler.dart';

class LanApiQrScanScreen extends StatefulWidget {
  const LanApiQrScanScreen({super.key});

  @override
  State<LanApiQrScanScreen> createState() => _LanApiQrScanScreenState();
}

class _LanApiQrScanScreenState extends State<LanApiQrScanScreen> {
  final MobileScannerController _controller = MobileScannerController();
  bool _hasPopped = false;
  bool _cameraGranted = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    var status = await Permission.camera.status;
    if (!status.isGranted) {
      status = await Permission.camera.request();
    }
    if (!mounted) return;
    if (status.isGranted) {
      setState(() => _cameraGranted = true);
    } else {
      setState(() {
        _error = 'Kamera-Berechtigung wird benötigt.';
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_hasPopped) return;
    final code = capture.barcodes
        .map((b) => b.rawValue)
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .firstOrNull;
    if (code == null) return;

    try {
      final decoded = jsonDecode(code);
      if (decoded is! Map) return;
      final payload = DevicePairQrPayload.fromJsonMap(decoded);

      _hasPopped = true;
      Navigator.of(context).pop(payload);
    } catch (_) {
      // ignore invalid payloads; keep scanning
    }
  }

  Widget _buildScannerArea() {
    if (_cameraGranted) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: MobileScanner(
          controller: _controller,
          onDetect: _onDetect,
        ),
      );
    }
    if (_error != null) {
      return const SizedBox.shrink();
    }
    return const Center(child: CircularProgressIndicator());
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Zentralserver: QR scannen'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              const Text(
                'Scanne den QR-Code aus der Zentralserver-Admin-Oberfläche. '
                'Die Admin-UI muss über eine LAN-IP erreichbar sein (nicht localhost). '
                'Das permanente Secret wird erst nach der Registrierung gespeichert.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              if (error != null) ...[
                Text(
                  error,
                  style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),
              ],
              Expanded(
                child: _buildScannerArea(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
