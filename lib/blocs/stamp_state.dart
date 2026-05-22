import 'package:equatable/equatable.dart';
import 'package:nfc_time_tracking/models/employee.dart';
import 'package:nfc_time_tracking/models/stamp_event.dart';

sealed class StampState extends Equatable {
  const StampState();

  @override
  List<Object?> get props => [];
}

class StampIdle extends StampState {
  const StampIdle({
    this.nfcAvailable = true,
    this.adminModeEnabled = false,
    this.adminTagConfigured = false,
    this.adminEnrollmentActive = false,
    this.adminPinConfigured = false,
  });

  final bool nfcAvailable;
  final bool adminModeEnabled;
  final bool adminTagConfigured;
  final bool adminEnrollmentActive;
  final bool adminPinConfigured;

  @override
  List<Object?> get props => [
        nfcAvailable,
        adminModeEnabled,
        adminTagConfigured,
        adminEnrollmentActive,
        adminPinConfigured,
      ];
}

class StampProcessing extends StampState {
  const StampProcessing();
}

class StampSuccess extends StampState {
  const StampSuccess({
    required this.employee,
    required this.stampEvent,
  });

  final Employee employee;
  final StampEvent stampEvent;

  String get operationLabel {
    return stampEvent.type == StampType.clockIn ? 'eingestempelt' : 'ausgestempelt';
  }

  @override
  List<Object?> get props => [employee, stampEvent];
}

class StampError extends StampState {
  const StampError(this.message, {this.unknownTagUid});

  final String message;
  final String? unknownTagUid;

  @override
  List<Object?> get props => [message, unknownTagUid];
}
