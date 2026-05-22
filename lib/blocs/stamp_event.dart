import 'package:equatable/equatable.dart';

sealed class StampBlocEvent extends Equatable {
  const StampBlocEvent();

  @override
  List<Object?> get props => [];
}

class NfcTagScanned extends StampBlocEvent {
  const NfcTagScanned(this.tagId);

  final String tagId;

  @override
  List<Object?> get props => [tagId];
}

class ManualStamp extends StampBlocEvent {
  const ManualStamp(this.employeeId);

  final String employeeId;

  @override
  List<Object?> get props => [employeeId];
}

class ResetToIdle extends StampBlocEvent {
  const ResetToIdle();
}

class InitializeStamping extends StampBlocEvent {
  const InitializeStamping();
}

class RequestAdminEnrollment extends StampBlocEvent {
  const RequestAdminEnrollment();
}

class LockAdmin extends StampBlocEvent {
  const LockAdmin();
}

/// Prüft anhand der Uhr, ob die Admin-Sperrfrist (Kalenderzeit) abgelaufen ist
/// — z. B. nach App-Resume, wenn der [Timer] im Hintergrund nicht lief.
class CheckAdminAutoLockDeadline extends StampBlocEvent {
  const CheckAdminAutoLockDeadline();
}

class UnlockAdminWithPin extends StampBlocEvent {
  const UnlockAdminWithPin(this.pin);

  final String pin;

  @override
  List<Object?> get props => [pin];
}

class RefreshAdminPinStatus extends StampBlocEvent {
  const RefreshAdminPinStatus();
}
