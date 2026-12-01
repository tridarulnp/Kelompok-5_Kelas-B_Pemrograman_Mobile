import 'dart:convert';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../core/app_exceptions.dart';
import '../models/facility_report.dart';

abstract class AuthService {
  Future<AuthUser> signIn({
    required String email,
    required String password,
    required UserRole expectedRole,
  });

  Future<AuthUser> registerStudent({
    required String name,
    required String nim,
    required String email,
    required String password,
  });

  Future<AuthUser> updateProfile({
    required AuthUser currentUser,
    required String name,
    required String identifier,
    required String department,
    required String phone,
  });
}

/// Autentikasi & Otorisasi murni menggunakan Firebase Auth + profil peran Cloud Firestore.
/// Tidak ada akun hardcode atau login palsu.
class FirebaseAuthService implements AuthService {
  final AppConfig config;
  final http.Client _client;

  FirebaseAuthService({
    required this.config,
    http.Client? client,
  }) : _client = client ?? http.Client();

  @override
  Future<AuthUser> signIn({
    required String email,
    required String password,
    required UserRole expectedRole,
  }) async {
    _ensureConfigured();

    final http.Response res;
    try {
      res = await _client.post(
        config.firebaseAuthUri('signInWithPassword'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email.trim(),
          'password': password,
          'returnSecureToken': true,
        }),
      );
    } catch (e) {
      throw AuthFailureException(
        code: 'AUTH_NETWORK_ERROR',
        message: 'Tidak dapat terhubung ke layanan autentikasi Firebase: $e',
      );
    }

    final body = _decodeJson(res.body);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw AuthFailureException(
        code: _extractFirebaseError(body),
        statusCode: res.statusCode,
        message: _friendlyFirebaseAuthError(_extractFirebaseError(body)),
      );
    }

    final uid = body['localId']?.toString() ?? '';
    final idToken = body['idToken']?.toString() ?? '';
    final userEmail = body['email']?.toString() ?? email.trim();

    if (uid.isEmpty || idToken.isEmpty) {
      throw const AuthFailureException(
        code: 'INVALID_AUTH_PAYLOAD',
        message: 'Respons autentikasi Firebase tidak lengkap.',
      );
    }

    // Ambil profil & peran (role) dari koleksi `users/{uid}` di Firestore
    final profile = await _fetchUserProfile(uid: uid, idToken: idToken);
    final actualRole = profile['role'] == 'admin' ? UserRole.admin : UserRole.student;

    if (actualRole != expectedRole) {
      throw AuthFailureException(
        code: 'ROLE_MISMATCH',
        message:
            'Akun ini terdaftar sebagai ${actualRole == UserRole.admin ? "Admin Sarpras" : "Mahasiswa"}, bukan ${expectedRole == UserRole.admin ? "Admin Sarpras" : "Mahasiswa"}.',
      );
    }

    return AuthUser(
      uid: uid,
      name: profile['name']?.isNotEmpty == true ? profile['name']! : userEmail,
      email: userEmail,
      identifier: profile['identifier'] ?? '',
      department: profile['department'] ?? '',
      phone: profile['phone'] ?? '',
      role: actualRole,
      idToken: idToken,
    );
  }

  @override
  Future<AuthUser> registerStudent({
    required String name,
    required String nim,
    required String email,
    required String password,
  }) async {
    _ensureConfigured();

    final http.Response res;
    try {
      res = await _client.post(
        config.firebaseAuthUri('signUp'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email.trim(),
          'password': password,
          'returnSecureToken': true,
        }),
      );
    } catch (e) {
      throw AuthFailureException(
        code: 'AUTH_NETWORK_ERROR',
        message: 'Tidak dapat terhubung ke layanan pendaftaran Firebase: $e',
      );
    }

    final body = _decodeJson(res.body);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw AuthFailureException(
        code: _extractFirebaseError(body),
        statusCode: res.statusCode,
        message: _friendlyFirebaseAuthError(_extractFirebaseError(body)),
      );
    }

    final uid = body['localId']?.toString() ?? '';
    final idToken = body['idToken']?.toString() ?? '';
    final userEmail = body['email']?.toString() ?? email.trim();

    if (uid.isEmpty || idToken.isEmpty) {
      throw const AuthFailureException(
        code: 'INVALID_AUTH_PAYLOAD',
        message: 'Respons registrasi Firebase tidak lengkap.',
      );
    }

    // Simpan profil mahasiswa ke Cloud Firestore `users/{uid}`
    await _saveUserProfile(
      uid: uid,
      idToken: idToken,
      name: name.trim(),
      identifier: nim.trim().toUpperCase(),
      email: userEmail,
      role: 'student',
    );

    return AuthUser(
      uid: uid,
      name: name.trim(),
      email: userEmail,
      identifier: nim.trim().toUpperCase(),
      role: UserRole.student,
      idToken: idToken,
    );
  }

  void _ensureConfigured() {
    if (!config.isFirebaseAuthConfigured || !config.isFirestoreConfigured) {
      throw const AppConfigException(
        code: 'FIREBASE_NOT_CONFIGURED',
        message:
            'Konfigurasi Firebase belum diisi. Jalankan dengan --dart-define-from-file=.env.json (FIREBASE_PROJECT_ID & FIREBASE_WEB_API_KEY).',
      );
    }
  }

  Future<Map<String, String>> _fetchUserProfile({
    required String uid,
    required String idToken,
  }) async {
    final res = await _client.get(
      config.firestoreDocumentUri('users', uid),
      headers: {'Authorization': 'Bearer $idToken'},
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw AuthFailureException(
        code: 'PROFILE_NOT_FOUND',
        statusCode: res.statusCode,
        message: 'Profil hak akses pengguna tidak ditemukan di Cloud Firestore.',
      );
    }
    final map = _decodeJson(res.body);
    final fields = (map['fields'] as Map<String, dynamic>?) ?? {};
    String readStr(String key) =>
        (fields[key] as Map<String, dynamic>?)?['stringValue']?.toString() ?? '';

    return {
      'name': readStr('name'),
      'identifier': readStr('identifier'),
      'department': readStr('department'),
      'phone': readStr('phone'),
      'role': readStr('role'),
    };
  }

  @override
  Future<AuthUser> updateProfile({
    required AuthUser currentUser,
    required String name,
    required String identifier,
    required String department,
    required String phone,
  }) async {
    _ensureConfigured();
    final res = await _client.patch(
      config.firestoreDocumentUri('users', currentUser.uid),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${currentUser.idToken}',
      },
      body: jsonEncode({
        'fields': {
          'name': {'stringValue': name.trim()},
          'identifier': {'stringValue': identifier.trim()},
          'department': {'stringValue': department.trim()},
          'phone': {'stringValue': phone.trim()},
          'email': {'stringValue': currentUser.email},
          'role': {'stringValue': currentUser.isAdmin ? 'admin' : 'student'},
        },
      }),
    );

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw AuthFailureException(
        code: 'PROFILE_UPDATE_FAILED',
        statusCode: res.statusCode,
        message: 'Gagal memperbarui profil di Cloud Firestore (HTTP ${res.statusCode}).',
      );
    }

    return currentUser.copyWith(
      name: name.trim(),
      identifier: identifier.trim(),
      department: department.trim(),
      phone: phone.trim(),
    );
  }

  Future<void> _saveUserProfile({
    required String uid,
    required String idToken,
    required String name,
    required String identifier,
    required String email,
    required String role,
  }) async {
    final res = await _client.patch(
      config.firestoreDocumentUri('users', uid),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $idToken',
      },
      body: jsonEncode({
        'fields': {
          'name': {'stringValue': name},
          'identifier': {'stringValue': identifier},
          'email': {'stringValue': email},
          'role': {'stringValue': role},
        },
      }),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw AuthFailureException(
        code: 'PROFILE_SAVE_FAILED',
        statusCode: res.statusCode,
        message: 'Akun dibuat, namun gagal menyimpan profil peran ke Firestore.',
      );
    }
  }

  Map<String, dynamic> _decodeJson(String raw) {
    try {
      final parsed = jsonDecode(raw);
      return parsed is Map<String, dynamic> ? parsed : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  String _extractFirebaseError(Map<String, dynamic> body) {
    final err = body['error'];
    if (err is Map<String, dynamic> && err['message'] != null) {
      return err['message'].toString();
    }
    return 'AUTH_ERROR';
  }

  String _friendlyFirebaseAuthError(String code) {
    switch (code) {
      case 'EMAIL_NOT_FOUND':
      case 'INVALID_PASSWORD':
      case 'INVALID_LOGIN_CREDENTIALS':
        return 'Email atau password salah.';
      case 'EMAIL_EXISTS':
        return 'Email sudah terdaftar. Silakan masuk menggunakan akun tersebut.';
      case 'WEAK_PASSWORD : Password should be at least 6 characters':
      case 'WEAK_PASSWORD':
        return 'Password terlalu lemah (minimal 6 karakter).';
      case 'TOO_MANY_ATTEMPTS_TRY_LATER':
        return 'Terlalu banyak percobaan login. Silakan coba lagi nanti.';
      default:
        return 'Autentikasi gagal ($code).';
    }
  }
}
