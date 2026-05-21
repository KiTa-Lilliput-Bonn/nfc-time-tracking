import 'package:nfc_time_tracking/services/secure_string_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AdminConfigService {
  AdminConfigService({
    required SharedPreferences preferences,
    required SecureStringStore secureStore,
  })  : _preferences = preferences,
        _secureStore = secureStore;

  static const String _adminTagIdKey = 'admin_tag_id';

  final SharedPreferences _preferences;
  final SecureStringStore _secureStore;

  String? _cachedAdminTagId;
  bool _loaded = false;

  /// Einmalig vor synchronem Zugriff auf [adminTagId] aus [configureDependencies] aufrufen.
  Future<void> ensureLoaded() async {
    if (_loaded) return;
    final raw = await readStringWithLegacyMigration(
      secure: _secureStore,
      prefs: _preferences,
      key: _adminTagIdKey,
    );
    _cachedAdminTagId = _normalize(raw);
    _loaded = true;
  }

  String? get adminTagId => _cachedAdminTagId;

  Future<void> setAdminTagId(String tagId) async {
    final normalized = _normalize(tagId);
    if (normalized == null) {
      throw ArgumentError('Ungültige Tag-ID.');
    }
    await _secureStore.write(_adminTagIdKey, normalized);
    await _preferences.remove(_adminTagIdKey);
    _cachedAdminTagId = normalized;
    _loaded = true;
  }

  Future<void> clearAdminTagId() async {
    await _secureStore.delete(_adminTagIdKey);
    await _preferences.remove(_adminTagIdKey);
    _cachedAdminTagId = null;
    _loaded = true;
  }

  String? _normalize(String? rawTagId) {
    if (rawTagId == null) return null;
    final trimmed = rawTagId.trim().toUpperCase();
    if (trimmed.isEmpty) return null;
    return trimmed;
  }
}
