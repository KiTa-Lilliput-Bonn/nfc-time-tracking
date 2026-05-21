import 'package:flutter/material.dart';
import 'package:nfc_time_tracking/models/employee.dart';
import 'package:nfc_time_tracking/models/stamp_event.dart';
import 'package:nfc_time_tracking/models/stamp_local_time.dart';

const _confirmationTextStyle = TextStyle(
  color: Colors.white,
  fontSize: 20,
  fontWeight: FontWeight.w600,
);

class ConfirmationOverlay extends StatelessWidget {
  const ConfirmationOverlay({
    super.key,
    required this.employee,
    required this.stampEvent,
  });

  final Employee employee;
  final StampEvent stampEvent;

  @override
  Widget build(BuildContext context) {
    final isClockIn = stampEvent.type == StampType.clockIn;
    final operation = isClockIn ? 'eingestempelt' : 'ausgestempelt';
    final bgColor = isClockIn ? Colors.green.shade600 : Colors.red.shade600;
    final wall = stampLocalWallClock(stampEvent);
    final timeText =
        '${wall.hour.toString().padLeft(2, '0')}:${wall.minute.toString().padLeft(2, '0')}';

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            blurRadius: 14,
            offset: Offset(0, 6),
            color: Colors.black26,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            '${employee.name} $operation um',
            textAlign: TextAlign.center,
            style: _confirmationTextStyle,
          ),
          Text(
            '$timeText Uhr',
            textAlign: TextAlign.center,
            style: _confirmationTextStyle,
          ),
        ],
      ),
    );
  }
}
