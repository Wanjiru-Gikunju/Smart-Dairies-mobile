import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Sign-in tokens, kept in the phone's secure storage (as in Lishe Poa).
class TokenStorage {
  TokenStorage([FlutterSecureStorage? storage]) : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const _access = 'access_token';
  static const _refresh = 'refresh_token';
  static const _name = 'user_name';

  Future<String?> accessToken() => _storage.read(key: _access);
  Future<String?> refreshToken() => _storage.read(key: _refresh);
  Future<String?> userName() => _storage.read(key: _name);

  Future<void> save({required String access, required String refresh, String? name}) async {
    await _storage.write(key: _access, value: access);
    await _storage.write(key: _refresh, value: refresh);
    if (name != null) await _storage.write(key: _name, value: name);
  }

  Future<void> clear() async {
    await _storage.delete(key: _access);
    await _storage.delete(key: _refresh);
  }
}
