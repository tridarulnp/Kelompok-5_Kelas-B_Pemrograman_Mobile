import 'package:campus_facility_app/config/app_config.dart';
import 'package:campus_facility_app/main.dart';
import 'package:campus_facility_app/models/facility_report.dart';
import 'package:campus_facility_app/repositories/report_repository.dart';
import 'package:campus_facility_app/services/auth_service.dart';
import 'package:campus_facility_app/services/cloudinary_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _testConfig = AppConfig(
  cloudinaryCloudName: 'test-cloud',
  cloudinaryUploadPreset: 'unsigned_preset',
  cloudinaryFolder: 'silapor_sarpras',
  firebaseProjectId: 'test-project',
  firebaseWebApiKey: 'test-key',
);

class _FakeAuth implements AuthService {
  @override
  Future<AuthUser> registerStudent({
    required String name,
    required String nim,
    required String email,
    required String password,
  }) async {
    return AuthUser(
      uid: 'u-stu-1',
      name: name,
      email: email,
      identifier: nim,
      role: UserRole.student,
      idToken: 'jwt',
    );
  }

  @override
  Future<AuthUser> signIn({
    required String email,
    required String password,
    required UserRole expectedRole,
  }) async {
    return AuthUser(
      uid: expectedRole == UserRole.admin ? 'u-adm-1' : 'u-stu-1',
      name: expectedRole == UserRole.admin ? 'Petugas Sarpras' : 'Pelapor Uji',
      email: email,
      identifier: expectedRole == UserRole.admin ? 'ADM-01' : 'D121241001',
      role: expectedRole,
      idToken: 'jwt',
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

class _FakeRepo implements ReportRepository {
  final List<FacilityReport> _data = [
    const FacilityReport(
      id: 'doc-1',
      code: 'SAR-2041',
      title: 'Kursi kelas rusak',
      location: 'Gedung A, R.203',
      category: 'Mebel & Ruang Kelas',
      timeAgo: '12 mnt lalu',
      createdAtLabel: '12 Nov 2026, 10.24',
      status: ReportStatus.pending,
      imageUrl: '',
      photoUrls: [],
      reporterUid: 'u-stu-1',
      reporterName: 'Pelapor Uji (D121241001)',
      description: 'Engsel dudukan kursi patah.',
      staffResponse: 'Laporan Anda sedang menunggu verifikasi dari tim Sarpras kampus.',
    ),
  ];

  @override
  Future<FacilityReport> createReport(
    FacilityReport report, {
    required String idToken,
  }) async {
    final created = report.copyWith(id: 'doc-${_data.length + 1}');
    _data.insert(0, created);
    return created;
  }

  @override
  Future<List<FacilityReport>> fetchReports({required String idToken}) async {
    return List<FacilityReport>.unmodifiable(_data);
  }

  @override
  Future<FacilityReport> updateReport(
    FacilityReport updated, {
    required String idToken,
  }) async {
    final idx = _data.indexWhere((e) => e.id == updated.id);
    if (idx != -1) _data[idx] = updated;
    return updated;
  }
}

void main() {
  void setIphone15ProViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets('AuthPage has zero hardcoded credentials & Admin flow works end-to-end',
      (WidgetTester tester) async {
    setIphone15ProViewport(tester);

    await tester.pumpWidget(
      CampusFacilityApp(
        config: _testConfig,
        authService: _FakeAuth(),
        repository: _FakeRepo(),
        cloudinaryService: CloudinaryService(config: _testConfig),
      ),
    );

    // 1. Layar awal: Pilih Peran (Selamat Datang!)
    expect(find.text('Selamat Datang!'), findsOneWidget);
    expect(find.text('Mahasiswa'), findsOneWidget);
    expect(find.text('Admin / Petugas'), findsOneWidget);

    // Pilih Admin / Petugas -> masuk ke form Login Admin
    await tester.tap(find.text('Admin / Petugas'));
    await tester.pumpAndSettle();

    // Pastikan input email & password mulai kosong (tidak ada hardcode akun)
    final textFields = tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(textFields.length, 2);
    expect(textFields[0].controller?.text, isEmpty);
    expect(textFields[1].controller?.text, isEmpty);

    await tester.enterText(find.byType(TextField).at(0), 'admin@gmail.com');
    await tester.enterText(find.byType(TextField).at(1), 'password123');
    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();

    // Dashboard Admin tampil dengan 0 overflow
    expect(find.text('TOTAL TIKET LAPORAN'), findsOneWidget);
    expect(find.text('Lapor Baru'), findsNothing); // FAB hanya untuk Mahasiswa

    // Buka Detail Laporan sesuai prototipe
    await tester.scrollUntilVisible(find.text('Kursi kelas rusak'), 200);
    await tester.tap(find.text('Kursi kelas rusak'));
    await tester.pumpAndSettle();

    expect(find.text('Detail Laporan'), findsOneWidget);
    expect(find.text('Foto Dokumentasi (SAR-2041)'), findsOneWidget);
    expect(find.text('Deskripsi Kerusakan'), findsOneWidget);
    expect(find.text('Tanggapan Petugas Sarpras'), findsOneWidget);
    expect(find.text('Update Progres'), findsOneWidget);
  });

  testWidgets('Student flow hides admin Update Progres & shows Lapor Baru FAB',
      (WidgetTester tester) async {
    setIphone15ProViewport(tester);

    await tester.pumpWidget(
      CampusFacilityApp(
        config: _testConfig,
        authService: _FakeAuth(),
        repository: _FakeRepo(),
        cloudinaryService: CloudinaryService(config: _testConfig),
      ),
    );

    // Pilih Mahasiswa -> masuk ke form Login Mahasiswa
    await tester.tap(find.text('Mahasiswa'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), 'mahasiswa@gmail.com');
    await tester.enterText(find.byType(TextField).at(1), 'password123');
    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();

    // Mahasiswa melihat tombol Lapor Baru
    expect(find.text('Lapor Baru'), findsOneWidget);

    // Scroll penuh ke bawah agar kartu laporan tidak tertutup FAB Lapor Baru
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -320));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Kursi kelas rusak'));
    await tester.pumpAndSettle();

    // Authorization UI: Mahasiswa TIDAK melihat tombol Update Progres
    expect(find.text('Detail Laporan'), findsOneWidget);
    expect(find.text('Tambah Foto'), findsOneWidget);
    expect(find.text('Update Progres'), findsNothing);

    // Kembali ke Dashboard dan buka halaman Lapor Baru (cek 0 overflow)
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lapor Baru'));
    await tester.pumpAndSettle();
    expect(find.text('Buat Laporan Baru'), findsOneWidget);
    expect(find.text('Kirim Laporan'), findsOneWidget);
  });
}
