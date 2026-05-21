import 'package:flutter/material.dart';

class ScanPrompt extends StatefulWidget {
  const ScanPrompt({
    super.key,
    required this.nfcAvailable,
  });

  final bool nfcAvailable;

  @override
  State<ScanPrompt> createState() => _ScanPromptState();
}

class _ScanPromptState extends State<ScanPrompt> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
      lowerBound: 0.92,
      upperBound: 1.05,
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final statusText = widget.nfcAvailable
        ? 'Bitte NFC-Tag auf der Rückseite platzieren'
        : 'NFC nicht verfügbar – manuell stempeln';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ScaleTransition(
          scale: _controller,
          child: const Icon(
            Icons.nfc,
            size: 120,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          statusText,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
