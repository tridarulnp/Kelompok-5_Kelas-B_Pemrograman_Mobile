import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'api_client.dart';

class SecureSessionStore implements SessionStore {
  final FlutterSecureStorage storage;
  static const _key = 'campusFacilityBearer';
  const SecureSessionStore({this.storage = const FlutterSecureStorage()});
  @override
  Future<String?> read() => storage.read(key: _key);
  @override
  Future<void> write(String token) => storage.write(key: _key, value: token);
  @override
  Future<void> clear() => storage.delete(key: _key);
}
