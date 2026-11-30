import 'api_client.dart';

enum ApiReportStatus { pending, inProgress, completed, rejected }

class ReportPhoto {
  final String id, url, mime;
  final int size;
  ReportPhoto.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String, url = j['url'] as String,
        mime = j['mime'] as String, size = j['size'] as int;
}
class ReportUpdate {
  final String id, oldStatus, status, officerName;
  final String? response;
  final DateTime createdAt;
  ReportUpdate.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String, oldStatus = j['oldStatus'] as String,
        status = j['status'] as String, officerName = j['officerName'] as String,
        response = j['response'] as String?, createdAt = DateTime.parse(j['createdAt'] as String);
}
class ApiReport {
  final String id, code, facilityName, location, category, description;
  final String reporterId, reporterName;
  final String? officerResponse;
  final DateTime createdAt, updatedAt;
  final ApiReportStatus status;
  final List<ReportPhoto> photos;
  final List<ReportUpdate> updates;
  ApiReport.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String, code = j['code'] as String,
        facilityName = j['facilityName'] as String, location = j['location'] as String,
        category = j['category'] as String, description = j['description'] as String,
        reporterId = j['reporterId'] as String, reporterName = j['reporterName'] as String,
        officerResponse = j['officerResponse'] as String?,
        createdAt = DateTime.parse(j['createdAt'] as String),
        updatedAt = DateTime.parse(j['updatedAt'] as String),
        status = ApiReportStatus.values.byName(j['status'] as String),
        photos = (j['photos'] as List).map((p) => ReportPhoto.fromJson(Map<String, dynamic>.from(p as Map))).toList(),
        updates = (j['updates'] as List).map((p) => ReportUpdate.fromJson(Map<String, dynamic>.from(p as Map))).toList();
  String get title => facilityName;
  String get imageUrl => photos.isEmpty ? '' : photos.first.url;
  String get timeAgo {
    final elapsed = DateTime.now().toUtc().difference(createdAt);
    if (elapsed.inMinutes < 1) return 'Baru saja';
    if (elapsed.inHours < 1) return '${elapsed.inMinutes} mnt lalu';
    if (elapsed.inDays < 1) return '${elapsed.inHours} jam lalu';
    return '${elapsed.inDays} hari lalu';
  }
}
class ApiStats {
  final int total, pending, inProgress, completed, rejected;
  final double resolutionRate;
  ApiStats.fromJson(Map<String, dynamic> j)
      : total = j['total'] as int, pending = j['pending'] as int,
        inProgress = j['inProgress'] as int, completed = j['completed'] as int,
        rejected = j['rejected'] as int, resolutionRate = (j['resolutionRate'] as num).toDouble();
}
class ReportPage {
  final List<ApiReport> reports;
  final int page, pageSize, total, totalPages;
  ReportPage.fromJson(Map<String, dynamic> j)
      : reports = (j['data'] as List).map((r) => ApiReport.fromJson(Map<String, dynamic>.from(r as Map))).toList(),
        page = (j['meta'] as Map)['page'] as int,
        pageSize = (j['meta'] as Map)['pageSize'] as int,
        total = (j['meta'] as Map)['total'] as int,
        totalPages = (j['meta'] as Map)['totalPages'] as int;
}

class ApiReportRepository {
  final ApiClient api;
  ApiReportRepository(this.api);
  Future<ApiStats> fetchStats() async {
    final data = (await api.request('GET', 'dashboard'))['data'] as Map<String, dynamic>;
    return ApiStats.fromJson(data['stats'] as Map<String, dynamic>);
  }
  Future<List<ApiReport>> fetchRecentReports() async {
    final data = (await api.request('GET', 'dashboard'))['data'] as Map<String, dynamic>;
    return (data['recentReports'] as List).map((r) => ApiReport.fromJson(Map<String, dynamic>.from(r as Map))).toList();
  }
  Future<ReportPage> list({int page = 1, int pageSize = 20,
      ApiReportStatus? status, String? query, DateTime? from, DateTime? to}) async =>
      ReportPage.fromJson(await api.request('GET', 'reports', query: {
        'page': '$page', 'pageSize': '$pageSize', if (status != null) 'status': status.name,
        if (query != null && query.trim().isNotEmpty) 'q': query,
        if (from != null) 'from': from.toUtc().toIso8601String(),
        if (to != null) 'to': to.toUtc().toIso8601String(),
      }));
  Future<ApiReport> detail(String id) async => ApiReport.fromJson(
      (await api.request('GET', 'reports/${Uri.encodeComponent(id)}'))['data'] as Map<String, dynamic>);
  Future<void> updateStatus(String reportId, ApiReportStatus newStatus, {String? response}) async {
    await api.request('PATCH', 'reports/${Uri.encodeComponent(reportId)}/status',
        body: {'status': newStatus.name, 'response': ?response});
  }
  Future<ApiReport> respond(String id, String response) async => ApiReport.fromJson(
      (await api.request('PATCH', 'reports/${Uri.encodeComponent(id)}/status',
          body: {'response': response}))['data'] as Map<String, dynamic>);
  Future<Map<String, dynamic>> statistics({DateTime? from, DateTime? to}) async =>
      (await api.request('GET', 'statistics', query: {
        if (from != null) 'from': from.toUtc().toIso8601String(),
        if (to != null) 'to': to.toUtc().toIso8601String(),
      }))['data'] as Map<String, dynamic>;
}
