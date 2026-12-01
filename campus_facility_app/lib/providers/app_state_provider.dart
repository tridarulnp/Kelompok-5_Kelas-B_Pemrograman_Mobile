import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../config/app_config.dart';
import '../core/app_exceptions.dart';
import '../models/facility_report.dart';
import '../repositories/report_repository.dart';
import '../services/auth_service.dart';
import '../services/cloudinary_service.dart';

/// State Management utama menggunakan Provider (ChangeNotifier).
/// Single source of truth: Auth -> Firebase Auth, Data -> Cloud Firestore, Media -> Cloudinary.
class AppStateProvider extends ChangeNotifier {
  final AppConfig config;
  final AuthService _authService;
  final ReportRepository _repository;
  final CloudinaryService _cloudinaryService;

  AppStateProvider({
    required this.config,
    required AuthService authService,
    required ReportRepository repository,
    required CloudinaryService cloudinaryService,
  })  : _authService = authService,
        _repository = repository,
        _cloudinaryService = cloudinaryService;

  AuthUser? _currentUser;
  List<FacilityReport> _reports = [];
  ReportStatus? _selectedStatusFilter;
  String _searchQuery = '';
  bool _isLoading = false;
  String? _errorMessage;

  AuthUser? get currentUser => _currentUser;
  bool get isAuthenticated => _currentUser != null;
  bool get isAdmin => _currentUser?.isAdmin ?? false;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  ReportStatus? get selectedStatusFilter => _selectedStatusFilter;
  String get searchQuery => _searchQuery;

  List<FacilityReport> get visibleReports {
    final user = _currentUser;
    if (user == null) return const [];
    if (user.isAdmin) return List.unmodifiable(_reports);
    // Authorization: mahasiswa hanya melihat laporan miliknya sendiri.
    return List.unmodifiable(
      _reports.where((r) => r.reporterUid == user.uid),
    );
  }

  List<FacilityReport> get filteredReports {
    Iterable<FacilityReport> list = visibleReports;

    if (_selectedStatusFilter != null) {
      list = list.where((r) => r.status == _selectedStatusFilter);
    }

    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.trim().toLowerCase();
      list = list.where(
        (r) =>
            r.title.toLowerCase().contains(q) ||
            r.code.toLowerCase().contains(q) ||
            r.location.toLowerCase().contains(q) ||
            r.category.toLowerCase().contains(q),
      );
    }

    return list.toList();
  }

  FacilityDashboardStats get stats {
    final source = visibleReports;
    final total = source.length;
    final pending = source.where((r) => r.status == ReportStatus.pending).length;
    final inProgress =
        source.where((r) => r.status == ReportStatus.inProgress).length;
    final completed =
        source.where((r) => r.status == ReportStatus.completed).length;
    final rejected =
        source.where((r) => r.status == ReportStatus.rejected).length;
    final rate = total == 0 ? 0.0 : ((completed / total) * 100);
    return FacilityDashboardStats(
      total: total,
      pending: pending,
      inProgress: inProgress,
      completed: completed,
      rejected: rejected,
      resolutionRate: double.parse(rate.toStringAsFixed(1)),
    );
  }

  Future<bool> login({
    required String email,
    required String password,
    required UserRole role,
  }) async {
    _errorMessage = null;
    if (email.trim().isEmpty || !email.contains('@')) {
      _errorMessage = 'Format email tidak valid.';
      notifyListeners();
      return false;
    }
    if (password.length < 6) {
      _errorMessage = 'Password minimal 6 karakter.';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    notifyListeners();

    try {
      _currentUser = await _authService.signIn(
        email: email.trim(),
        password: password,
        expectedRole: role,
      );
      await loadReports();
      return true;
    } on AppException catch (e) {
      _errorMessage = e.message;
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = 'Gagal masuk: $e';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> registerStudent({
    required String name,
    required String nim,
    required String email,
    required String password,
  }) async {
    _errorMessage = null;
    if (name.trim().length < 2 || nim.trim().isEmpty) {
      _errorMessage = 'Nama lengkap dan NIM wajib diisi.';
      notifyListeners();
      return false;
    }
    if (!email.contains('@') || password.length < 6) {
      _errorMessage = 'Gunakan email valid dan password minimal 6 karakter.';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    notifyListeners();

    try {
      _currentUser = await _authService.registerStudent(
        name: name.trim(),
        nim: nim.trim(),
        email: email.trim(),
        password: password,
      );
      await loadReports();
      return true;
    } on AppException catch (e) {
      _errorMessage = e.message;
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = 'Gagal mendaftar: $e';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  void logout() {
    _currentUser = null;
    _reports = [];
    _selectedStatusFilter = null;
    _searchQuery = '';
    _errorMessage = null;
    _isLoading = false;
    notifyListeners();
  }

  Future<AuthUser> updateUserProfile({
    required String name,
    required String identifier,
    required String department,
    required String phone,
  }) async {
    final user = _currentUser;
    if (user == null) {
      throw const AuthFailureException(
        code: 'UNAUTHENTICATED',
        message: 'Sesi berakhir. Silakan login kembali.',
      );
    }
    if (name.trim().length < 2) {
      throw const AuthFailureException(
        code: 'INVALID_PROFILE',
        message: 'Nama lengkap minimal 2 karakter.',
      );
    }

    final updated = await _authService.updateProfile(
      currentUser: user,
      name: name,
      identifier: identifier,
      department: department,
      phone: phone,
    );
    _currentUser = updated;
    notifyListeners();
    return updated;
  }

  Future<void> loadReports() async {
    final user = _currentUser;
    if (user == null) return;

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      _reports = List<FacilityReport>.from(
        await _repository.fetchReports(idToken: user.idToken),
      );
    } on AppException catch (e) {
      _errorMessage = e.message;
    } catch (e) {
      _errorMessage = 'Gagal memuat laporan: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void setStatusFilter(ReportStatus? status) {
    if (_selectedStatusFilter == status) {
      _selectedStatusFilter = null;
    } else {
      _selectedStatusFilter = status;
    }
    notifyListeners();
  }

  void clearStatusFilter() {
    _selectedStatusFilter = null;
    notifyListeners();
  }

  void setSearchQuery(String value) {
    _searchQuery = value;
    notifyListeners();
  }

  /// Upload foto langsung ke Cloudinary (Single Source of Truth, tanpa fallback lokal).
  Future<CloudinaryUploadResult> uploadPhotoToCloudinary({
    required XFile file,
    required String reportCode,
  }) {
    return _cloudinaryService.uploadPhoto(file: file, reportCode: reportCode);
  }

  /// Membuat laporan baru dan menyimpannya ke Cloud Firestore.
  Future<FacilityReport> addReport({
    required String title,
    required String location,
    required String category,
    required String description,
    required List<String> cloudinaryPhotoUrls,
  }) async {
    final user = _currentUser;
    if (user == null) {
      throw const AuthFailureException(
        code: 'UNAUTHENTICATED',
        message: 'Sesi berakhir. Silakan login kembali.',
      );
    }

    final now = DateTime.now();
    final ticketSuffix = (now.millisecondsSinceEpoch % 10000).toString().padLeft(4, '0');
    final formattedDate =
        '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}, ${now.hour.toString().padLeft(2, '0')}.${now.minute.toString().padLeft(2, '0')}';

    final newReport = FacilityReport(
      id: '',
      code: 'SAR-$ticketSuffix',
      title: title.trim(),
      location: location.trim(),
      category: category.trim(),
      timeAgo: 'Baru saja',
      createdAtLabel: formattedDate,
      status: ReportStatus.pending,
      imageUrl: cloudinaryPhotoUrls.isNotEmpty ? cloudinaryPhotoUrls.first : '',
      photoUrls: List<String>.unmodifiable(cloudinaryPhotoUrls),
      reporterUid: user.uid,
      reporterName: user.displayLabel,
      description: description.trim(),
      staffResponse: ReportStatus.pending.defaultStaffResponse,
    );

    final created = await _repository.createReport(
      newReport,
      idToken: user.idToken,
    );
    _reports = [created, ..._reports];
    notifyListeners();
    return created;
  }

  /// Mengunggah foto tambahan ke Cloudinary lalu langsung menyimpan secure_url ke Firestore.
  Future<FacilityReport> attachPhotoToReport({
    required FacilityReport report,
    required XFile file,
  }) async {
    final user = _currentUser;
    if (user == null) {
      throw const AuthFailureException(
        code: 'UNAUTHENTICATED',
        message: 'Sesi berakhir. Silakan login kembali.',
      );
    }
    if (!user.isAdmin && report.reporterUid != user.uid) {
      throw const AuthFailureException(
        code: 'FORBIDDEN',
        message: 'Anda tidak memiliki izin menambah foto pada laporan ini.',
      );
    }

    final uploadResult = await _cloudinaryService.uploadPhoto(
      file: file,
      reportCode: report.code,
    );

    final updatedUrls = [...report.photoUrls, uploadResult.secureUrl];
    final updated = report.copyWith(
      photoUrls: updatedUrls,
      imageUrl: report.imageUrl.isEmpty ? uploadResult.secureUrl : report.imageUrl,
    );

    final persisted = await _repository.updateReport(
      updated,
      idToken: user.idToken,
    );
    _replaceLocalReport(persisted);
    return persisted;
  }

  /// Authorization check: hanya Admin Sarpras yang diizinkan memperbarui status & tanggapan tiket.
  Future<FacilityReport> updateReportProgress({
    required FacilityReport report,
    required ReportStatus newStatus,
    required String staffResponse,
  }) async {
    final user = _currentUser;
    if (user == null) {
      throw const AuthFailureException(
        code: 'UNAUTHENTICATED',
        message: 'Sesi berakhir. Silakan login kembali.',
      );
    }
    if (!user.isAdmin) {
      throw const AuthFailureException(
        code: 'FORBIDDEN',
        message: 'Akses ditolak: hanya Admin Sarpras yang dapat mengubah progres.',
      );
    }

    final updated = report.copyWith(
      status: newStatus,
      staffResponse: staffResponse.trim().isEmpty
          ? newStatus.defaultStaffResponse
          : staffResponse.trim(),
    );

    final persisted = await _repository.updateReport(
      updated,
      idToken: user.idToken,
    );
    _replaceLocalReport(persisted);
    return persisted;
  }

  void _replaceLocalReport(FacilityReport persisted) {
    final next = List<FacilityReport>.from(_reports);
    final idx = next.indexWhere((r) => r.id == persisted.id);
    if (idx != -1) {
      next[idx] = persisted;
    } else {
      next.insert(0, persisted);
    }
    _reports = next;
    notifyListeners();
  }
}
