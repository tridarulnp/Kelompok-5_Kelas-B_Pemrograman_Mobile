// Copy to campus_facility_app/lib/data/ beside the other adapter files.
import '../main.dart' as ui;
import 'api_report_repository.dart';

class RestReportRepository implements ui.ReportRepository {
  final ApiReportRepository repository;
  RestReportRepository(this.repository);

  @override
  Future<ui.FacilityDashboardStats> fetchStats() async {
    final s = await repository.fetchStats();
    return ui.FacilityDashboardStats(total:s.total,pending:s.pending,
      inProgress:s.inProgress,completed:s.completed,rejected:s.rejected,
      resolutionRate:s.resolutionRate);
  }

  @override
  Future<List<ui.FacilityReport>> fetchRecentReports() async {
    final all = <ApiReport>[];
    var page=1;
    while(true) {
      final result=await repository.list(page:page,pageSize:100);
      all.addAll(result.reports);
      if(page>=result.totalPages) break;
      page++;
    }
    return all.map((r) => ui.FacilityReport(
        id:r.id,code:r.code,title:r.title,location:r.location,category:r.category,
        timeAgo:r.timeAgo,status:ui.ReportStatus.values.byName(r.status.name),
        imageUrl:r.imageUrl.isEmpty?'':repository.api.photoUrl(r.imageUrl),
        reporterName:r.reporterName,description:r.description,
      )).toList();
  }

  @override
  Future<void> updateStatus(String reportId,ui.ReportStatus newStatus) async {
    await repository.updateStatus(reportId,ApiReportStatus.values.byName(newStatus.name));
  }
}
