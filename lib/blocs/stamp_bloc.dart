import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:nfc_time_tracking/blocs/stamp_event.dart';
import 'package:nfc_time_tracking/blocs/stamp_state.dart';
import 'package:nfc_time_tracking/repositories/employee_repository.dart';
import 'package:nfc_time_tracking/services/admin_config_service.dart';
import 'package:nfc_time_tracking/services/nfc_service.dart';
import 'package:nfc_time_tracking/services/stamp_service.dart';

class StampBloc extends Bloc<StampBlocEvent, StampState> {
  StampBloc({
    required EmployeeRepository employeeRepository,
    required StampService stampService,
    required NfcService nfcService,
    required AdminConfigService adminConfigService,
    this.initialAdminUnlocked = false,
    this.resetDelay = const Duration(seconds: 5),
    this.scanCooldown = const Duration(seconds: 5),
    this.adminAutoLockDelay = const Duration(minutes: 5),
    DateTime Function()? clock,
  })  : _employeeRepository = employeeRepository,
        _stampService = stampService,
        _nfcService = nfcService,
        _adminConfigService = adminConfigService,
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
  }

  final EmployeeRepository _employeeRepository;
  final StampService _stampService;
  final NfcService _nfcService;
  final AdminConfigService _adminConfigService;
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

  Future<void> initialize() async {
    add(const InitializeStamping());
  }

  Future<void> _onInitializeStamping(
    InitializeStamping event,
    Emitter<StampState> emit,
  ) async {
    try {
      _adminTagId = _adminConfigService.adminTagId;
      final available = await _nfcService.isAvailable();
      _isNfcAvailable = available;
      emit(
        StampIdle(
          nfcAvailable: available,
          adminModeEnabled: _isAdminModeEnabled,
          adminTagConfigured: _adminTagId != null,
          adminEnrollmentActive: _isAdminEnrollmentActive,
        ),
      );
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
    emit(
      StampIdle(
        nfcAvailable: _isNfcAvailable,
        adminModeEnabled: _isAdminModeEnabled,
        adminTagConfigured: false,
        adminEnrollmentActive: true,
      ),
    );
  }

  Future<void> _onNfcTagScanned(
    NfcTagScanned event,
    Emitter<StampState> emit,
  ) async {
    _tryLockAdminIfDeadlineElapsed(emit);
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
    _tryLockAdminIfDeadlineElapsed(emit);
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
    _tryLockAdminIfDeadlineElapsed(emit);
    final current = state;
    if (current is StampIdle) {
      emit(current);
      return;
    }
    _adminTagId ??= _adminConfigService.adminTagId;
    emit(
      StampIdle(
        nfcAvailable: _isNfcAvailable,
        adminModeEnabled: _isAdminModeEnabled,
        adminTagConfigured: _adminTagId != null,
        adminEnrollmentActive: _isAdminEnrollmentActive,
      ),
    );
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
    emit(
      StampIdle(
        nfcAvailable: _isNfcAvailable,
        adminModeEnabled: false,
        adminTagConfigured: _adminTagId != null,
        adminEnrollmentActive: _isAdminEnrollmentActive,
      ),
    );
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
  void _tryLockAdminIfDeadlineElapsed(Emitter<StampState> emit) {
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
    emit(
      StampIdle(
        nfcAvailable: _isNfcAvailable,
        adminModeEnabled: false,
        adminTagConfigured: _adminTagId != null,
        adminEnrollmentActive: _isAdminEnrollmentActive,
      ),
    );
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
