import 'dart:convert';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../core/app_exceptions.dart';
import '../models/facility_report.dart';

abstract class ReportRepository {
  Future<List<FacilityReport>> fetchReports({required String idToken});
  Future<FacilityReport> createReport(
    FacilityReport report, {
    required String idToken,
  });
  Future<FacilityReport> updateReport(
    FacilityReport updated, {
    required String idToken,
  });
}

/// Repository murni Cloud Firestore (Single Source of Truth data laporan).
/// Tidak ada MockRepository, tidak ada data dummy, tidak ada fallback diam-diam.
class FirestoreReportRepository implements ReportRepository {
  final AppConfig config;
  final http.Client _client;

  FirestoreReportRepository({
    required this.config,
    http.Client? client,
  }) : _client = client ?? http.Client();

  void _ensureConfigured() {
    if (!config.isFirestoreConfigured) {
      throw const AppConfigException(
        code: 'FIRESTORE_NOT_CONFIGURED',
        message:
            'Konfigurasi Cloud Firestore belum diisi. Jalankan dengan --dart-define-from-file=.env.json (FIREBASE_PROJECT_ID).',
      );
    }
  }

  Map<String, String> _headers(String idToken) => {
        'Content-Type': 'application/json',
        if (idToken.trim().isNotEmpty) 'Authorization': 'Bearer $idToken',
      };

  @override
  Future<List<FacilityReport>> fetchReports({required String idToken}) async {
    _ensureConfigured();

    final http.Response res;
    try {
      final baseUri = config.firestoreCollectionUri('reports');
      final pagedUri = baseUri.replace(
        queryParameters: {...baseUri.queryParameters, 'pageSize': '150'},
      );
      res = await _client.get(
        pagedUri,
        headers: _headers(idToken),
      );
    } catch (e) {
      throw RepositoryException(
        code: 'FIRESTORE_NETWORK_ERROR',
        message: 'Gagal terhubung ke Cloud Firestore: $e',
      );
    }

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw RepositoryException(
        code: 'FIRESTORE_READ_FAILED',
        statusCode: res.statusCode,
        message: 'Gagal memuat laporan dari Firestore (HTTP ${res.statusCode}).',
      );
    }

    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final docs = (decoded['documents'] as List<dynamic>?) ?? const [];

    return docs.map((doc) {
      final map = doc as Map<String, dynamic>;
      final docId = (map['name']?.toString() ?? '').split('/').last;
      final fields = (map['fields'] as Map<String, dynamic>?) ?? const {};
      final plain = _fromFirestoreFields(fields);
      return FacilityReport.fromFirestore(plain, docId);
    }).toList();
  }

  @override
  Future<FacilityReport> createReport(
    FacilityReport report, {
    required String idToken,
  }) async {
    _ensureConfigured();

    final http.Response res;
    try {
      res = await _client.post(
        config.firestoreCollectionUri('reports'),
        headers: _headers(idToken),
        body: jsonEncode({'fields': _toFirestoreFields(report.toFirestore())}),
      );
    } catch (e) {
      throw RepositoryException(
        code: 'FIRESTORE_NETWORK_ERROR',
        message: 'Gagal mengirim laporan ke Cloud Firestore: $e',
      );
    }

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw RepositoryException(
        code: 'FIRESTORE_CREATE_FAILED',
        statusCode: res.statusCode,
        message: 'Gagal menyimpan laporan baru (HTTP ${res.statusCode}).',
      );
    }

    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final createdId = (decoded['name']?.toString() ?? '').split('/').last;
    return createdId.isNotEmpty ? report.copyWith(id: createdId) : report;
  }

  @override
  Future<FacilityReport> updateReport(
    FacilityReport updated, {
    required String idToken,
  }) async {
    _ensureConfigured();

    if (updated.id.trim().isEmpty) {
      throw const RepositoryException(
        code: 'INVALID_DOCUMENT_ID',
        message: 'ID dokumen laporan tidak valid untuk pembaruan.',
      );
    }

    final http.Response res;
    try {
      res = await _client.patch(
        config.firestoreDocumentUri('reports', updated.id),
        headers: _headers(idToken),
        body: jsonEncode({'fields': _toFirestoreFields(updated.toFirestore())}),
      );
    } catch (e) {
      throw RepositoryException(
        code: 'FIRESTORE_NETWORK_ERROR',
        message: 'Gagal memperbarui laporan di Cloud Firestore: $e',
      );
    }

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw RepositoryException(
        code: 'FIRESTORE_UPDATE_FAILED',
        statusCode: res.statusCode,
        message: 'Gagal memperbarui data laporan (HTTP ${res.statusCode}).',
      );
    }

    return updated;
  }

  Map<String, dynamic> _fromFirestoreFields(Map<String, dynamic> fields) {
    final plain = <String, dynamic>{};
    for (final entry in fields.entries) {
      final val = entry.value;
      if (val is Map<String, dynamic>) {
        if (val.containsKey('stringValue')) {
          plain[entry.key] = val['stringValue'];
        } else if (val.containsKey('arrayValue')) {
          final arr =
              (val['arrayValue'] as Map<String, dynamic>?)?['values'] as List<dynamic>? ??
                  const [];
          plain[entry.key] = arr
              .whereType<Map<String, dynamic>>()
              .map((item) => item['stringValue']?.toString() ?? '')
              .where((s) => s.isNotEmpty)
              .toList();
        }
      }
    }
    return plain;
  }

  Map<String, dynamic> _toFirestoreFields(Map<String, dynamic> plain) {
    final out = <String, dynamic>{};
    for (final entry in plain.entries) {
      if (entry.value is List) {
        out[entry.key] = {
          'arrayValue': {
            'values': (entry.value as List)
                .map((item) => {'stringValue': item.toString()})
                .toList(),
          },
        };
      } else {
        out[entry.key] = {'stringValue': entry.value?.toString() ?? ''};
      }
    }
    return out;
  }
}
