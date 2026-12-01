enum UserRole {
  student,
  admin,
}

class AuthUser {
  final String uid;
  final String name;
  final String email;
  final String identifier;
  final String department;
  final String phone;
  final UserRole role;
  final String idToken;

  const AuthUser({
    required this.uid,
    required this.name,
    required this.email,
    required this.identifier,
    this.department = '',
    this.phone = '',
    required this.role,
    required this.idToken,
  });

  AuthUser copyWith({
    String? name,
    String? identifier,
    String? department,
    String? phone,
  }) {
    return AuthUser(
      uid: uid,
      name: name ?? this.name,
      email: email,
      identifier: identifier ?? this.identifier,
      department: department ?? this.department,
      phone: phone ?? this.phone,
      role: role,
      idToken: idToken,
    );
  }

  bool get isAdmin => role == UserRole.admin;
  String get displayLabel => identifier.isNotEmpty ? '$name ($identifier)' : name;
}

enum ReportStatus {
  pending,
  inProgress,
  completed,
  rejected,
}

extension ReportStatusExt on ReportStatus {
  String get label {
    switch (this) {
      case ReportStatus.pending:
        return 'Menunggu';
      case ReportStatus.inProgress:
        return 'Diproses';
      case ReportStatus.completed:
        return 'Selesai';
      case ReportStatus.rejected:
        return 'Ditolak';
    }
  }

  String get defaultStaffResponse {
    switch (this) {
      case ReportStatus.pending:
        return 'Laporan Anda sedang menunggu verifikasi dari tim Sarpras kampus.';
      case ReportStatus.inProgress:
        return 'Tim teknisi Sarpras sedang menangani laporan ini di lokasi terkait.';
      case ReportStatus.completed:
        return 'Perbaikan telah selesai dilakukan dan diverifikasi oleh petugas Sarpras.';
      case ReportStatus.rejected:
        return 'Laporan ditolak karena duplikasi atau di luar cakupan fasilitas kampus.';
    }
  }
}

class FacilityReport {
  final String id;
  final String code;
  final String title;
  final String location;
  final String category;
  final String timeAgo;
  final String createdAtLabel;
  final ReportStatus status;
  final String imageUrl;
  final List<String> photoUrls;
  final String reporterUid;
  final String reporterName;
  final String description;
  final String staffResponse;

  const FacilityReport({
    required this.id,
    required this.code,
    required this.title,
    required this.location,
    required this.category,
    required this.timeAgo,
    required this.createdAtLabel,
    required this.status,
    required this.imageUrl,
    required this.photoUrls,
    required this.reporterUid,
    required this.reporterName,
    required this.description,
    required this.staffResponse,
  });

  FacilityReport copyWith({
    String? id,
    ReportStatus? status,
    String? staffResponse,
    List<String>? photoUrls,
    String? imageUrl,
  }) {
    return FacilityReport(
      id: id ?? this.id,
      code: code,
      title: title,
      location: location,
      category: category,
      timeAgo: timeAgo,
      createdAtLabel: createdAtLabel,
      status: status ?? this.status,
      imageUrl: imageUrl ?? this.imageUrl,
      photoUrls: photoUrls ?? this.photoUrls,
      reporterUid: reporterUid,
      reporterName: reporterName,
      description: description,
      staffResponse: staffResponse ?? this.staffResponse,
    );
  }

  factory FacilityReport.fromFirestore(Map<String, dynamic> data, String docId) {
    final status = _statusFromString(data['status']?.toString());
    final imageUrl = data['imageUrl']?.toString() ?? '';
    final rawPhotos = data['photoUrls'];
    final photos = rawPhotos is List
        ? rawPhotos.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : (imageUrl.isNotEmpty ? <String>[imageUrl] : <String>[]);

    return FacilityReport(
      id: docId,
      code: data['code']?.toString() ?? '',
      title: data['title']?.toString() ?? '',
      location: data['location']?.toString() ?? '',
      category: data['category']?.toString() ?? '',
      timeAgo: data['timeAgo']?.toString() ?? '',
      createdAtLabel: data['createdAtLabel']?.toString() ?? '',
      status: status,
      imageUrl: imageUrl.isNotEmpty ? imageUrl : (photos.isNotEmpty ? photos.first : ''),
      photoUrls: photos,
      reporterUid: data['reporterUid']?.toString() ?? '',
      reporterName: data['reporterName']?.toString() ?? '',
      description: data['description']?.toString() ?? '',
      staffResponse: data['staffResponse']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'code': code,
      'title': title,
      'location': location,
      'category': category,
      'timeAgo': timeAgo,
      'createdAtLabel': createdAtLabel,
      'status': status.name,
      'imageUrl': imageUrl,
      'photoUrls': photoUrls,
      'reporterUid': reporterUid,
      'reporterName': reporterName,
      'description': description,
      'staffResponse': staffResponse,
    };
  }

  static ReportStatus _statusFromString(String? val) {
    switch (val) {
      case 'inProgress':
        return ReportStatus.inProgress;
      case 'completed':
        return ReportStatus.completed;
      case 'rejected':
        return ReportStatus.rejected;
      default:
        return ReportStatus.pending;
    }
  }
}

class FacilityDashboardStats {
  final int total;
  final int pending;
  final int inProgress;
  final int completed;
  final int rejected;
  final double resolutionRate;

  const FacilityDashboardStats({
    required this.total,
    required this.pending,
    required this.inProgress,
    required this.completed,
    required this.rejected,
    required this.resolutionRate,
  });
}
