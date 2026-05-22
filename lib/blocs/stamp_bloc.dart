import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:nfc_time_tracking/blocs/stamp_event.dart';
import 'package:nfc_time_tracking/blocs/stamp_state.dart';
import 'package:nfc_time_tracking/repositories/employee_repository.dart';
import 'package:nfc_time_tracking/services/admin_config_service.dart';
import 'package:nfc_time_tracking/services/admin_pin_service.dart';
import 'package:nfc_time_tracking/services/nfc_service.dart';
import 'package:nfc_time_tracking/services/stamp_service.dart';

class StampBloc extends Bloc<StampBlocEvent, StampState> {
  StampBloc({
    required EmployeeRepository employeeRepository,
    required StampService stampService,
    required NfcService nfcService,
    required AdminConfigService adminConfigService,
    required AdminPinService adminPinService,
    this.initialAdminUnlocked = false,
    this.resetDelay = const Duration(seconds: 5),
    this.scanCooldown = const Duration(seconds: 5),
    this.adminAutoLockDelay = const Duration(minutes: 5),
    DateTime Function()? clock,
  })  : _employeeRepository = employeeRepository,
        _stampService = stampService,
        _nfcService = nfcService,
        _adminConfigService = adminConfigService,
        _adminPinService = adminPinService,
        _isAdminModeEnabled = initialAdminUnlocked,
        _clock = clock ?? DateTime.now,
        super(const StampIdle()) {
    on<InitializeStamping>(_onInitializeStamping);
    on<NfcTagScanned>(_onNfcTagScanned);
    on<ManualStamp>(_onManualStamp);
    on<ResetToIdle>(_onResetToIdle);
    on<RequestAdminEnrollment>(_onRequestAdminEnrollment);
    on<LockAdmin>(_onLockAdmin);
    on<CheckAdminAutoLockDeadline>(_onCheckAdminAutoLockDeadline);
    on<UnlockAdminWithPin>(_onUnlockAdminWithPin);
    on<RefreshAdminPinStatus>(_onRefreshAdminPinStatus);
  }

  final EmployeeRepository _employeeRepository;
  final StampService _stampService;
  final NfcService _nfcService;
  final AdminConfigService _adminConfigService;
  final AdminPinService _adminPinService;
  final bool initialAdminUnlocked;
  final Duration resetDelay;
  final Duration scanCooldown;
  final Duration adminAutoLockDelay;
  final DateTime Function() _clock;
  bool _isNfcAvailable = true;
  bool _isAdminModeEnabled;
  bool _isAdminEnrollmentActive = false;
  String? _adminTagId;

  Timer? _resetTimer;
  Timer? _adminAutoLockTimer;
  DateTime? _adminAutoLockDeadline;
  final Map<String, DateTime> _lastScanTimes = <String, DateTime>{};

  StampIdle _idleState() {
    return StampIdle(
      nfcAvailable: _isNfcAvailable,
      adminModeEnabled: _isAdminModeEnabled,
      adminTagConfigured: _adminTagId != null,
      adminEnrollmentActive: _isAdminEnrollmentActive,
      adminPinConfigured: _adminPinService.isPinConfigured,
    );
  }

  Future<void> initialize() async {
    add(const InitializeStamping());
  }

  Future<void> _onInitializeStamping(
    InitializeStamping event,
    Emitter<StampState> emit,
  ) async {
    try {
      _adminTagId = _adminConfigService.adminTagId;
      await _adminPinService.ensureLoaded();
      final available = await _nfcService.isAvailable();
      _isNfcAvailable = available;
      emit(_idleState());
      if (_isAdminModeEnabled) {
        _scheduleAdminAutoLock();
      }
      if (available) {
        await _nfcService.startListening(
          onTagDiscovered: (tagId) => add(NfcTagScanned(tagId)),
        );
      }
    } catch (_) {
      emit(const StampError('NFC konnte nicht initialisiert werden.'));
      _scheduleReset();
    }
  }

  Future<void> _onRequestAdminEnrollment(
    RequestAdminEnrollment event,
    Emitter<StampState> emit,
  ) async {
    _adminTagId = _adminConfigService.adminTagId;
    if (_adminTagId != null) {
      emit(const StampError('Admin-Tag ist bereits eingerichtet.'));
      _scheduleReset();
      return;
    }
    _isAdminEnrollmentActive = true;
    emit(_idleState());
  }

  Future<void> _onUnlockAdminWithPin(
    UnlockAdminWithPin event,
    Emitter<StampState> emit,
  ) async {
    _tryLockAdminIfDeadlineExpired(emit);
    if (_isAdminModeEnabled) {
      return;
    }
    _adminTagId ??= _adminConfigService.adminTagId;
    await _adminPinService.ensureLoaded();
    if (_adminTagId == null) {
      emit(const StampError('Admin-Tag zuerst einrichten.'));
      _scheduleReset();
      return;
    }
    if (!_adminPinService.isPinConfigured) {
      emit(const StampError('Admin-PIN nicht eingerichtet.'));
      _scheduleReset();
      return;
    }

    final result = await _adminPinService.verifyPin(event.pin);
    switch (result.kind) {
      case AdminPinVerifyResultKind.success:
        _enableAdminMode();
        emit(const StampError('Admin-Modus aktiviert.'));
        _scheduleReset();
      case AdminPinVerifyResultKind.invalidFormat:
        emit(const StampError('PIN muss genau 6 Ziffern haben.'));
        _scheduleReset();
      case AdminPinVerifyResultKind.wrongPin:
        emit(const StampError('Falsche Admin-PIN.'));
        _scheduleReset();
      case AdminPinVerifyResultKind.lockedOut:
        final secs = result.retryAfterSeconds ?? 0;
        final minutes = (secs / 60).ceil();
        emit(StampError(
          'Zu viele Fehlversuche. Bitte in $minutes Min. erneut versuchen.',
        ));
        _scheduleReset();
      case AdminPinVerifyResultKind.notConfigured:
        emit(const StampError('Admin-PIN nicht eingerichtet.'));
        _scheduleReset();
    }
  }

  Future<void> _onRefreshAdminPinStatus(
    RefreshAdminPinStatus event,
    Emitter<StampState> emit,
  ) async {
    await _adminPinService.ensureLoaded();
    final current = state;
    if (current is StampIdle) {
      emit(_idleState());
      return;
    }
    _adminTagId ??= _adminConfigService.adminTagId;
    emit(_idleState());
  }

  Future<void> _onNfcTagScanned(
    NfcTagScanned event,
    Emitter<StampState> emit,
  ) async {
    _tryLockAdminIfDeadlineExpired(emit);
    try {
      final normalizedTagId = event.tagId.trim().toUpperCase();
      final now = _clock();
      final lastScan = _lastScanTimes[normalizedTagId];
      if (lastScan != null && now.difference(lastScan) < scanCooldown) {
        return;
      }
      _lastScanTimes[normalizedTagId] = now;

      _adminTagId ??= _adminConfigService.adminTagId;

      if (_isAdminEnrollmentActive) {
        if (_adminTagId == null) {
          await _adminConfigService.setAdminTagId(normalizedTagId);
          _adminTagId = normalizedTagId;
          _isAdminEnrollmentActive = false;
          _enableAdminMode();
          emit(const StampError(
              'Admin-Tag eingerichtet. Admin-Modus aktiviert.'));
          _scheduleReset();
          return;
        }
        _isAdminEnrollmentActive = false;
      }

      if (_adminTagId != null && _isAdminTag(normalizedTagId)) {
        _enableAdminMode();
        emit(const StampError('Admin-Modus aktiviert.'));
        _scheduleReset();
        return;
      }

      emit(const StampProcessing());
      final employee =
          await _employeeRepository.getEmployeeByNfcTagId(normalizedTagId);
      if (employee == null) {
        emit(
            StampError('Unbekannter NFC-Tag.', unknownTagUid: normalizedTagId));
        _scheduleReset();
        return;
      }

      final stampEvent = await _stampService.stamp(employee.id);
      emit(StampSuccess(employee: employee, stampEvent: stampEvent));
      _scheduleReset();
    } catch (_) {
      emit(const StampError(
          'Speichern fehlgeschlagen. Bitte erneut versuchen.'));
      _scheduleReset();
    }
  }

  Future<void> _onManualStamp(
    ManualStamp event,
    Emitter<StampState> emit,
  ) async {
    _tryLockAdminIfDeadlineExpired(emit);
    try {
      emit(const StampProcessing());
      final employee =
          await _employeeRepository.getEmployeeById(event.employeeId);
      if (employee == null) {
        emit(const StampError('Mitarbeiter nicht gefunden.'));
        _scheduleReset();
        return;
      }

      final stampEvent = await _stampService.stamp(employee.id);
      emit(StampSuccess(employee: employee, stampEvent: stampEvent));
      _scheduleReset();
    } catch (_) {
      emit(const StampError(
          'Speichern fehlgeschlagen. Bitte erneut versuchen.'));
      _scheduleReset();
    }
  }

  Future<void> _onResetToIdle(
    ResetToIdle event,
    Emitter<StampState> emit,
  ) async {
    _tryLockAdminIfDeadlineExpired(emit);
    final current = state;
    if (current is StampIdle) {
      emit(_idleState());
      return;
    }
    _adminTagId ??= _adminConfigService.adminTagId;
    await _adminPinService.ensureLoaded();
    emit(_idleState());
  }

  Future<void> _onLockAdmin(
    LockAdmin event,
    Emitter<StampState> emit,
  ) async {
    if (!_isAdminModeEnabled) {
      return;
    }
    _isAdminModeEnabled = false;
    _adminAutoLockDeadline = null;
    _adminAutoLockTimer?.cancel();
    _adminAutoLockTimer = null;
    _adminTagId ??= _adminConfigService.adminTagId;
    await _adminPinService.ensureLoaded();
    emit(_idleState());
  }

  void _scheduleReset() {
    _resetTimer?.cancel();
    _resetTimer = Timer(resetDelay, () {
      add(const ResetToIdle());
    });
  }

  void _enableAdminMode() {
    _isAdminModeEnabled = true;
    _scheduleAdminAutoLock();
  }

  /// Sperrfrist in Kalenderzeit ab [adminAutoLockDelay] ab jetzt.
  void _scheduleAdminAutoLock() {
    _adminAutoLockDeadline = _clock().add(adminAutoLockDelay);
    _rescheduleAdminAutoLockTimer();
  }

  void _rescheduleAdminAutoLockTimer() {
    _adminAutoLockTimer?.cancel();
    _adminAutoLockTimer = null;
    final deadline = _adminAutoLockDeadline;
    if (!_isAdminModeEnabled || deadline == null) {
      return;
    }
    final remaining = deadline.difference(_clock());
    if (remaining <= Duration.zero) {
      add(const LockAdmin());
      return;
    }
    _adminAutoLockTimer = Timer(remaining, () => add(const LockAdmin()));
  }

  /// Sofortige Sperre wenn die Kalenderfrist abgelaufen ist (vor weiterer Logik im selben Handler).
  void _tryLockAdminIfDeadlineExpired(Emitter<StampState> emit) {
    if (!_isAdminModeEnabled || _adminAutoLockDeadline == null) {
      return;
    }
    if (_clock().isBefore(_adminAutoLockDeadline!)) {
      return;
    }
    _isAdminModeEnabled = false;
    _adminAutoLockDeadline = null;
    _adminAutoLockTimer?.cancel();
    _adminAutoLockTimer = null;
    _adminTagId ??= _adminConfigService.adminTagId;
    emit(_idleState());
  }

  Future<void> _onCheckAdminAutoLockDeadline(
    CheckAdminAutoLockDeadline event,
    Emitter<StampState> emit,
  ) async {
    if (!_isAdminModeEnabled || _adminAutoLockDeadline == null) {
      return;
    }
    if (_clock().isBefore(_adminAutoLockDeadline!)) {
      _rescheduleAdminAutoLockTimer();
      return;
    }
    add(const LockAdmin());
  }

  bool _isAdminTag(String normalizedScannedTagId) {
    final normalizedAdmin = _adminTagId?.trim().toUpperCase();
    if (normalizedAdmin == null || normalizedAdmin.isEmpty) return false;
    return normalizedScannedTagId.trim().toUpperCase() == normalizedAdmin;
  }

  @override
  Future<void> close() async {
    _resetTimer?.cancel();
    _adminAutoLockTimer?.cancel();
    await _nfcService.stopListening();
    return super.close();
  }
}
