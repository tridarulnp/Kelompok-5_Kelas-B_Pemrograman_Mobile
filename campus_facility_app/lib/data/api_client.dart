import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

abstract interface class SessionStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> clear();
}

class ApiException implements Exception {
  final int status;
  final String code, message;
  final Map<String, dynamic> fields;
  ApiException(this.status, this.code, this.message, [this.fields = const {}]);
  @override
  String toString() => '$code: $message';
}

class PhotoUpload {
  final String filename, mime;
  final Uint8List bytes;
  PhotoUpload({required this.filename, required this.mime, required this.bytes});
}

class ApiClient {
  final Uri baseUrl;
  final SessionStore sessions;
  final http.Client _http;
  final Duration timeout;
  final void Function()? onUnauthorized;
  String? _token;
  ApiClient({required this.baseUrl, required this.sessions,
    http.Client? client, this.timeout = const Duration(seconds: 30), this.onUnauthorized})
      : _http = client ?? http.Client() {
    if (!['http', 'https'].contains(baseUrl.scheme) ||
        baseUrl.host.isEmpty || baseUrl.hasQuery || baseUrl.hasFragment ||
        !baseUrl.path.endsWith('/api/v1/')) {
      throw ArgumentError('API_BASE_URL harus http(s)://host:port/api/v1/');
    }
  }

  Future<void> restoreSession() async { _token = await sessions.read(); }
  bool get hasSession => _token != null && _token!.isNotEmpty;
  Map<String, String> get imageHeaders =>
      _token == null ? {} : {'Authorization': 'Bearer $_token'};
  Uri uri(String path, [Map<String, String> query = const {}]) {
    final result = baseUrl.resolve(path);
    // Do not send bearer tokens to an arbitrary URL from a response.
    if (result.origin != baseUrl.origin ||
        !result.path.startsWith('/api/v1/')) {
      throw ArgumentError('URL di luar API');
    }
    return query.isEmpty ? result : result.replace(queryParameters: query);
  }
  String photoUrl(String path) => path.isEmpty ? '' : uri(path).toString();

  Future<Map<String, dynamic>> _decode(http.Response response) async {
    if (response.statusCode == 401) {
      _token = null;
      await sessions.clear();
      onUnauthorized?.call();
    }
    dynamic value;
    try { value = jsonDecode(response.body); }
    on FormatException {
      throw ApiException(response.statusCode, 'INVALID_RESPONSE',
          'Respons server bukan JSON');
    }
    if (value is! Map<String, dynamic>) {
      throw ApiException(response.statusCode, 'INVALID_RESPONSE', 'Respons tidak valid');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {

      final error = value['error'] as Map<String, dynamic>? ?? {};
      throw ApiException(response.statusCode,
          error['code'] as String? ?? 'HTTP_ERROR',
          error['message'] as String? ?? 'Permintaan gagal',
          Map<String, dynamic>.from(error['fields'] as Map? ?? {}));
    }
    return value;
  }

  Future<Map<String, dynamic>> request(String method, String path,
      {Map<String, dynamic>? body,
      Map<String, String> query = const {}}) async {
    final request = http.Request(method, uri(path, query));
    request.headers.addAll(imageHeaders);
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    try {
      final response = await (() async {
        final stream = await _http.send(request);
        return http.Response.fromStream(stream);
      })().timeout(timeout);
      return _decode(response);
    } on TimeoutException {
      throw ApiException(0, 'TIMEOUT', 'Waktu permintaan habis; periksa hasil sebelum mengirim ulang');
    } on http.ClientException {
      throw ApiException(0, 'NETWORK_ERROR', 'Tidak dapat terhubung ke server');
    }
  }

  Future<Map<String, dynamic>> _authenticate(String path, Map<String, dynamic> body) async {
    final result = await request('POST', path, body: body);
    final data = result['data'] as Map<String, dynamic>;
    final token = data['token'] as String;
    try { await sessions.write(token); }
    catch (_) {
      // Revoke the newly issued token if device storage fails.
      _token = token;
      try { await request('POST', 'auth/logout', body: {}); }
      finally { _token = null; }
      rethrow;
    }
    _token = token;
    return data;
  }
  Future<Map<String, dynamic>> register({required String name, required String nim,
    required String studyProgram, required String email, required String password}) =>
      _authenticate('auth/register', {'name': name, 'nim': nim,
        'studyProgram': studyProgram, 'email': email, 'password': password});
  Future<Map<String, dynamic>> login(String email, String password, {String? selectedRole}) =>
      _authenticate('auth/login', {'email': email, 'password': password,
        'selectedRole': ?selectedRole});
  Future<void> logout() async {
    // Network failure keeps the session so logout can be retried; no false success.
    await request('POST', 'auth/logout', body: {});
    _token = null;
    await sessions.clear();
  }
  Future<Map<String, dynamic>> me() async =>
      (await request('GET', 'me'))['data'] as Map<String, dynamic>;
  Future<Map<String, dynamic>> updateProfile(Map<String, dynamic> changes) async =>
      (await request('PATCH', 'me', body: changes))['data'] as Map<String, dynamic>;

  Future<Map<String, dynamic>> createReport({required String category,
      required String facilityName, required String location,
      required String description, List<PhotoUpload> photos = const []}) async {
    if (photos.length > 3 || photos.any((p) => p.bytes.length > 5 * 1024 * 1024)) {
      throw ArgumentError('Maksimal 3 foto, masing-masing 5 MiB');
    }
    final request = http.MultipartRequest('POST', uri('reports'));
    request.headers.addAll(imageHeaders);
    request.fields.addAll({'category': category, 'facilityName': facilityName,
      'location': location, 'description': description});
    for (final photo in photos) {
      request.files.add(http.MultipartFile.fromBytes('photos', photo.bytes,
          filename: photo.filename, contentType: MediaType.parse(photo.mime)));
    }
    try {
      final response = await (() async {
        return http.Response.fromStream(await _http.send(request));
      })().timeout(timeout);
      return (await _decode(response))['data'] as Map<String, dynamic>;
    } on TimeoutException {
      throw ApiException(0, 'TIMEOUT', 'Waktu unggah habis; periksa riwayat sebelum mengirim ulang');
    } on http.ClientException {
      throw ApiException(0, 'NETWORK_ERROR', 'Unggah gagal terhubung');
    }
  }

  Future<Uint8List> photoBytes(String protectedPath) async {
    try {
      final response = await _http.get(uri(protectedPath), headers: imageHeaders).timeout(timeout);
      if (response.statusCode != 200) await _decode(response);
      return response.bodyBytes;
    } on TimeoutException {
      throw ApiException(0, 'TIMEOUT', 'Waktu mengambil foto habis');
    } on http.ClientException {
      throw ApiException(0, 'NETWORK_ERROR', 'Foto gagal diambil');
    }
  }
  void close() => _http.close();
}
