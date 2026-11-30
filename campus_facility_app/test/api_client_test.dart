import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:campus_facility_app/data/api_client.dart';

class MemoryStore implements SessionStore {
  String? token;
  @override Future<String?> read() async => token;
  @override Future<void> write(String value) async { token = value; }
  @override Future<void> clear() async { token = null; }
}
void main() {
  test('restore adds bearer header, never query; external images refused', () async {
    final store = MemoryStore()..token = 'test-session';
    final api = ApiClient(baseUrl: Uri.parse('http://localhost:3000/api/v1/'), sessions: store,
      client: MockClient((r) async {
        expect(r.headers['Authorization'], 'Bearer test-session');
        expect(r.url.query, isEmpty);
        return http.Response('{"data":{"role":"student"}}', 200);
      }));
    await api.restoreSession();
    expect((await api.me())['role'], 'student');
    expect(() => api.photoUrl('https://example.com/photo'), throwsArgumentError);
    api.close();
  });
  test('non JSON 401 clears persisted token and notifies UI', () async {
    final store = MemoryStore()..token = 'old';
    var expired = false;
    final api = ApiClient(baseUrl: Uri.parse('http://localhost/api/v1/'), sessions: store,
      onUnauthorized: () { expired = true; },
      client: MockClient((r) async => http.Response('not json', 401)));
    await api.restoreSession();
    await expectLater(api.me(), throwsA(isA<ApiException>()));
    expect(store.token, isNull); expect(api.hasSession, false); expect(expired, true);
    api.close();
  });
  test('failed logout retains session; successful logout clears it', () async {
    final store = MemoryStore()..token = 'old';
    var fail = true;
    final api = ApiClient(baseUrl: Uri.parse('http://localhost/api/v1/'), sessions: store,
      client: MockClient((r) async => http.Response(jsonEncode(fail ? {'error':{'message':'offline'}} : {'data':{'loggedOut':true}}), fail ? 503 : 200)));
    await api.restoreSession();
    await expectLater(api.logout(), throwsA(isA<ApiException>()));
    expect(store.token, 'old'); fail = false; await api.logout(); expect(store.token, isNull);
    api.close();
  });
  test('login persists token and sends expected role only', () async {
    final store = MemoryStore();
    final api = ApiClient(baseUrl: Uri.parse('http://localhost/api/v1/'), sessions: store,
      client: MockClient((r) async {
        expect(jsonDecode(r.body)['selectedRole'], 'student');
        return http.Response('{"data":{"token":"new","user":{"role":"student"}}}', 200);
      }));
    await api.login('a@example.com', 'password', selectedRole:'student');
    expect(store.token, 'new'); expect(api.hasSession, true); api.close();
  });
}
