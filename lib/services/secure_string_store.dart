import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Schlüssel/Werte für sensible Strings (Android Keystore / verschlüsselter Speicher).
abstract class SecureStringStore {
  Future<String?> read(String key);

  Future<void> write(String key, String value);

  Future<void> delete(String key);
}

/// Produktiv: [FlutterSecureStorage].
class FlutterSecureStringStore implements SecureStringStore {
  FlutterSecureStringStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Für Unit-Tests.
class InMemorySecureStringStore implements SecureStringStore {
  final Map<String, String> _values = {};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }
}

/// Liest zuerst aus [SecureStringStore]; wenn leer, einmalig aus [SharedPreferences]
/// übernehmen, in Secure schreiben und den Legacy-Eintrag entfernen.
Future<String?> readStringWithLegacyMigration({
  required SecureStringStore secure,
  required SharedPreferences prefs,
  required String key,
}) async {
  final current = await secure.read(key);
  if (current != null && current.isNotEmpty) {
    return current;
  }
  final legacy = prefs.getString(key);
  if (legacy != null && legacy.isNotEmpty) {
    await secure.write(key, legacy);
    await prefs.remove(key);
    return legacy;
  }
  return null;
}
