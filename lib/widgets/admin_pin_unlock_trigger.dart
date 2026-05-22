import 'package:flutter/material.dart';

/// Dezenter Tap-Bereich oben links zum Öffnen der Admin-PIN-Eingabe.
class AdminPinUnlockTrigger extends StatelessWidget {
  const AdminPinUnlockTrigger({
    super.key,
    required this.visible,
    required this.onTap,
  });

  final bool visible;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (!visible) {
      return const SizedBox.shrink();
    }
    final color = Theme.of(context).colorScheme.onSurface;
    return Semantics(
      label: 'Admin-PIN',
      button: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Opacity(
              opacity: 0.3,
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
