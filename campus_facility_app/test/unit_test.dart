import 'dart:convert';
import 'dart:typed_data';

import 'package:campus_facility_app/config/app_config.dart';
import 'package:campus_facility_app/core/app_exceptions.dart';
import 'package:campus_facility_app/models/facility_report.dart';
import 'package:campus_facility_app/providers/app_state_provider.dart';
import 'package:campus_facility_app/repositories/report_repository.dart';
import 'package:campus_facility_app/services/auth_service.dart';
import 'package:campus_facility_app/services/cloudinary_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';

const _validConfig = AppConfig(
  cloudinaryCloudName: 'test-cloud',
  cloudinaryUploadPreset: 'unsigned_preset',
  cloudinaryFolder: 'silapor_sarpras',
  firebaseProjectId: 'test-firebase-project',
  firebaseWebApiKey: 'test-web-api-key',
);

const _emptyConfig = AppConfig(
  cloudinaryCloudName: '',
  cloudinaryUploadPreset: '',
  cloudinaryFolder: 'silapor_sarpras',
  firebaseProjectId: '',
  firebaseWebApiKey: '',
);

void main() {
  group('AppConfig Single Source of Truth', () {
    test('detects unconfigured vs configured state accurately', () {
      expect(_emptyConfig.isCloudinaryConfigured, isFalse);
      expect(_emptyConfig.isFirestoreConfigured, isFalse);
      expect(_emptyConfig.isFirebaseAuthConfigured, isFalse);

      expect(_validConfig.isCloudinaryConfigured, isTrue);
      expect(_validConfig.isFirestoreConfigured, isTrue);
      expect(_validConfig.isFirebaseAuthConfigured, isTrue);
      expect(
        _validConfig.cloudinaryUploadUri.toString(),
        'https://api.cloudinary.com/v1_1/test-cloud/image/upload',
      );
      expect(
        _validConfig.firestoreCollectionUri('reports').toString(),
        'https://firestore.googleapis.com/v1/projects/test-firebase-project/databases/(default)/documents/reports',
      );
    });
  });

  group('CloudinaryService (Zero Fallback)', () {
    test('throws AppConfigException when Cloudinary config is missing', () async {
      final service = CloudinaryService(config: _emptyConfig);
      final file = XFile.fromData(
        Uint8List.fromList([1, 2, 3, 4]),
        name: 'photo.jpg',
      );

      expect(
        () => service.uploadPhoto(file: file, reportCode: 'SAR-2041'),
        throwsA(
          isA<AppConfigException>().having(
            (e) => e.code,
            'code',
            'CLOUDINARY_NOT_CONFIGURED',
          ),
        ),
      );
    });

    test('throws CloudinaryUploadException on empty image file', () async {
      final service = CloudinaryService(
        config: _validConfig,
        client: MockClient((_) async => http.Response('{}', 200)),
      );
      final emptyFile = XFile.fromData(Uint8List(0), name: 'empty.jpg');

      expect(
        () => service.uploadPhoto(file: emptyFile, reportCode: 'SAR-2041'),
        throwsA(
          isA<CloudinaryUploadException>().having(
            (e) => e.code,
            'code',
            'EMPTY_IMAGE_FILE',
          ),
        ),
      );
    });

    test('uploads multipart image to Cloudinary and returns secure_url', () async {
      final mockClient = MockClient((request) async {
        expect(request.method, 'POST');
        expect(
          request.url.toString(),
          'https://api.cloudinary.com/v1_1/test-cloud/image/upload',
        );
        return http.Response(
          jsonEncode({
            'secure_url':
                'https://res.cloudinary.com/test-cloud/image/upload/v1/silapor_sarpras/sar_2041/img.jpg',
            'public_id': 'silapor_sarpras/sar_2041/img',
          }),
          200,
        );
      });

      final service = CloudinaryService(config: _validConfig, client: mockClient);
      final file = XFile.fromData(
        Uint8List.fromList([137, 80, 78, 71]),
        name: 'bukti.png',
      );

      final result = await service.uploadPhoto(file: file, reportCode: 'SAR-2041');
      expect(
        result.secureUrl,
        'https://res.cloudinary.com/test-cloud/image/upload/v1/silapor_sarpras/sar_2041/img.jpg',
      );
      expect(result.publicId, 'silapor_sarpras/sar_2041/img');
    });

    test('throws typed CloudinaryUploadException when Cloudinary rejects upload',
        () async {
      final mockClient = MockClient((_) async {
        return http.Response(
          jsonEncode({
            'error': {'message': 'Upload preset not found'},
          }),
          400,
        );
      });

      final service = CloudinaryService(config: _validConfig, client: mockClient);
      final file = XFile.fromData(
        Uint8List.fromList([1, 2, 3]),
        name: 'bukti.jpg',
      );

      expect(
        () => service.uploadPhoto(file: file, reportCode: 'SAR-2041'),
        throwsA(
          isA<CloudinaryUploadException>()
              .having((e) => e.code, 'code', 'UPLOAD_REJECTED')
              .having((e) => e.statusCode, 'statusCode', 400)
              .having((e) => e.message, 'message', contains('Upload preset not found')),
        ),
      );
    });
  });

  group('FirestoreReportRepository (Zero Dummy Fallback)', () {
    test('throws AppConfigException when Firebase projectId is missing', () async {
      final repo = FirestoreReportRepository(config: _emptyConfig);
      expect(
        () => repo.fetchReports(idToken: 'token'),
        throwsA(
          isA<AppConfigException>().having(
            (e) => e.code,
            'code',
            'FIRESTORE_NOT_CONFIGURED',
          ),
        ),
      );
    });

    test('fetches and parses Cloud Firestore documents accurately', () async {
      final mockClient = MockClient((request) async {
        expect(request.headers['Authorization'], 'Bearer jwt-token');
        return http.Response(
          jsonEncode({
            'documents': [
              {
                'name':
                    'projects/test-firebase-project/databases/(default)/documents/reports/doc-101',
                'fields': {
                  'code': {'stringValue': 'SAR-2041'},
                  'title': {'stringValue': 'Kursi kelas rusak'},
                  'location': {'stringValue': 'Gedung A, R.203'},
                  'category': {'stringValue': 'Mebel & Ruang Kelas'},
                  'timeAgo': {'stringValue': '10 mnt lalu'},
                  'createdAtLabel': {'stringValue': '12 Nov 2026, 10.24'},
                  'status': {'stringValue': 'pending'},
                  'imageUrl': {
                    'stringValue':
                        'https://res.cloudinary.com/test-cloud/image/upload/v1/chair.jpg',
                  },
                  'photoUrls': {
                    'arrayValue': {
                      'values': [
                        {
                          'stringValue':
                              'https://res.cloudinary.com/test-cloud/image/upload/v1/chair.jpg',
                        },
                      ],
                    },
                  },
                  'reporterUid': {'stringValue': 'uid-student-1'},
                  'reporterName': {'stringValue': 'Mahasiswa A (D121)'},
                  'description': {'stringValue': 'Engsel kursi patah.'},
                  'staffResponse': {'stringValue': 'Menunggu verifikasi.'},
                },
              },
            ],
          }),
          200,
        );
      });

      final repo = FirestoreReportRepository(
        config: _validConfig,
        client: mockClient,
      );
      final reports = await repo.fetchReports(idToken: 'jwt-token');
      expect(reports.length, 1);
      expect(reports.first.id, 'doc-101');
      expect(reports.first.code, 'SAR-2041');
      expect(reports.first.photoUrls.length, 1);
    });
  });

  group('FirebaseAuthService & AppStateProvider Authorization', () {
    test('rejects login when account role does not match selected role', () async {
      final mockClient = MockClient((request) async {
        if (request.url.host == 'identitytoolkit.googleapis.com') {
          return http.Response(
            jsonEncode({
              'localId': 'uid-student-1',
              'idToken': 'jwt-token',
              'email': 'mhs@kampus.ac.id',
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'fields': {
              'name': {'stringValue': 'Mahasiswa Satu'},
              'identifier': {'stringValue': 'D121241001'},
              'role': {'stringValue': 'student'},
            },
          }),
          200,
        );
      });

      final auth = FirebaseAuthService(config: _validConfig, client: mockClient);
      expect(
        () => auth.signIn(
          email: 'mhs@kampus.ac.id',
          password: 'secretpassword',
          expectedRole: UserRole.admin,
        ),
        throwsA(
          isA<AuthFailureException>().having((e) => e.code, 'code', 'ROLE_MISMATCH'),
        ),
      );
    });

    test('enforces student vs admin authorization and persists Cloudinary photo',
        () async {
      final store = <FacilityReport>[
        const FacilityReport(
          id: 'r1',
          code: 'SAR-2041',
          title: 'Kursi kelas rusak',
          location: 'Gedung A, R.203',
          category: 'Mebel & Ruang Kelas',
          timeAgo: '10 mnt lalu',
          createdAtLabel: '12 Nov 2026, 10.24',
          status: ReportStatus.pending,
          imageUrl: '',
          photoUrls: [],
          reporterUid: 'uid-student-1',
          reporterName: 'Mahasiswa Satu (D121241001)',
          description: 'Engsel patah.',
          staffResponse: 'Menunggu verifikasi.',
        ),
        const FacilityReport(
          id: 'r2',
          code: 'SAR-2042',
          title: 'AC Bocor',
          location: 'Gedung B, Lt. 2',
          category: 'Elektrikal & HVAC',
          timeAgo: '20 mnt lalu',
          createdAtLabel: '12 Nov 2026, 10.00',
          status: ReportStatus.inProgress,
          imageUrl: '',
          photoUrls: [],
          reporterUid: 'uid-student-2',
          reporterName: 'Mahasiswa Dua (D121241002)',
          description: 'Air menetes.',
          staffResponse: 'Teknisi menuju lokasi.',
        ),
      ];

      final fakeRepo = _InMemoryTestRepository(store);
      final fakeAuth = _TestAuthService();
      final fakeCloud = CloudinaryService(
        config: _validConfig,
        client: MockClient((_) async {
          return http.Response(
            jsonEncode({
              'secure_url':
                  'https://res.cloudinary.com/test-cloud/image/upload/v1/new.jpg',
              'public_id': 'new_id',
            }),
            200,
          );
        }),
      );

      final state = AppStateProvider(
        config: _validConfig,
        authService: fakeAuth,
        repository: fakeRepo,
        cloudinaryService: fakeCloud,
      );

      // 1. Login Mahasiswa: hanya lihat laporannya sendiri (r1), tidak bisa update progres
      final studentLoggedIn = await state.login(
        email: 'mhs1@kampus.ac.id',
        password: 'password123',
        role: UserRole.student,
      );
      expect(studentLoggedIn, isTrue);
      expect(state.visibleReports.length, 1);
      expect(state.visibleReports.first.id, 'r1');

      expect(
        () => state.updateReportProgress(
          report: store.first,
          newStatus: ReportStatus.completed,
          staffResponse: 'Selesai',
        ),
        throwsA(isA<AuthFailureException>().having((e) => e.code, 'code', 'FORBIDDEN')),
      );

      // 2. Login Admin: lihat semua laporan (r1 & r2), bisa upload foto ke Cloudinary & update status
      state.logout();
      final adminLoggedIn = await state.login(
        email: 'admin@kampus.ac.id',
        password: 'password123',
        role: UserRole.admin,
      );
      expect(adminLoggedIn, isTrue);
      expect(state.visibleReports.length, 2);

      final withPhoto = await state.attachPhotoToReport(
        report: store.first,
        file: XFile.fromData(Uint8List.fromList([1, 2, 3]), name: 'fix.jpg'),
      );
      expect(
        withPhoto.photoUrls.single,
        'https://res.cloudinary.com/test-cloud/image/upload/v1/new.jpg',
      );

      final updated = await state.updateReportProgress(
        report: withPhoto,
        newStatus: ReportStatus.completed,
        staffResponse: 'Sudah diperbaiki.',
      );
      expect(updated.status, ReportStatus.completed);
      expect(updated.staffResponse, 'Sudah diperbaiki.');
    });
  });
}

class _InMemoryTestRepository implements ReportRepository {
  final List<FacilityReport> items;
  _InMemoryTestRepository(this.items);

  @override
  Future<FacilityReport> createReport(
    FacilityReport report, {
    required String idToken,
  }) async {
    final created = report.copyWith(id: 'doc-${items.length + 1}');
    items.insert(0, created);
    return created;
  }

  @override
  Future<List<FacilityReport>> fetchReports({required String idToken}) async {
    return List<FacilityReport>.unmodifiable(items);
  }

  @override
  Future<FacilityReport> updateReport(
    FacilityReport updated, {
    required String idToken,
  }) async {
    final idx = items.indexWhere((e) => e.id == updated.id);
    if (idx != -1) items[idx] = updated;
    return updated;
  }
}

class _TestAuthService implements AuthService {
  @override
  Future<AuthUser> registerStudent({
    required String name,
    required String nim,
    required String email,
    required String password,
  }) async {
    return AuthUser(
      uid: 'uid-student-new',
      name: name,
      email: email,
      identifier: nim,
      role: UserRole.student,
      idToken: 'test-token',
    );
  }

  @override
  Future<AuthUser> signIn({
    required String email,
    required String password,
    required UserRole expectedRole,
  }) async {
    return AuthUser(
      uid: expectedRole == UserRole.admin ? 'uid-admin-1' : 'uid-student-1',
      name: expectedRole == UserRole.admin ? 'Admin Sarpras' : 'Mahasiswa Satu',
      email: email,
      identifier: expectedRole == UserRole.admin ? 'NIP-01' : 'D121241001',
      role: expectedRole,
      idToken: 'test-token',
    );
  }

  @override
  Future<AuthUser> updateProfile({
    required AuthUser currentUser,
    required String name,
    required String identifier,
    required String department,
    required String phone,
  }) async {
    return currentUser.copyWith(
      name: name,
      identifier: identifier,
      department: department,
      phone: phone,
    );
  }
}
