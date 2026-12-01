import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'config/app_config.dart';
import 'models/facility_report.dart';
import 'pages/analytics_page.dart';
import 'pages/auth_page.dart';
import 'pages/create_report_page.dart';
import 'pages/report_detail_page.dart';
import 'providers/app_state_provider.dart';
import 'repositories/report_repository.dart';
import 'services/auth_service.dart';
import 'services/cloudinary_service.dart';

void main() {
  runApp(const CampusFacilityApp());
}

class CampusFacilityApp extends StatelessWidget {
  final AppConfig? config;
  final AuthService? authService;
  final ReportRepository? repository;
  final CloudinaryService? cloudinaryService;

  const CampusFacilityApp({
    super.key,
    this.config,
    this.authService,
    this.repository,
    this.cloudinaryService,
  });

  @override
  Widget build(BuildContext context) {
    final resolvedConfig = config ?? AppConfig.fromEnvironment();
    return ChangeNotifierProvider<AppStateProvider>(
      create: (_) => AppStateProvider(
        config: resolvedConfig,
        authService:
            authService ?? FirebaseAuthService(config: resolvedConfig),
        repository:
            repository ?? FirestoreReportRepository(config: resolvedConfig),
        cloudinaryService:
            cloudinaryService ?? CloudinaryService(config: resolvedConfig),
      ),
      child: MaterialApp(
        title: 'SiLapor Sarpras',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          scaffoldBackgroundColor: const Color(0xFFF1F5F9),
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF0F766E),
            primary: const Color(0xFF0F766E),
            surface: Colors.white,
          ),
        ),
        home: const _RootGate(),
      ),
    );
  }
}

class _RootGate extends StatelessWidget {
  const _RootGate();

  @override
  Widget build(BuildContext context) {
    final isAuthenticated = context.select<AppStateProvider, bool>(
      (state) => state.isAuthenticated,
    );
    return isAuthenticated ? const DashboardScreen() : const AuthPage();
  }
}

// ==========================================
// VIBRANT COLORFUL MODERN MOBILE DASHBOARD
// ==========================================

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  static const int _dashboardMaxItems = 5;
  static const int _reportsPageStep = 15;

  int _currentNavIndex = 0;
  int _reportsLimit = _reportsPageStep;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openReportDetail(FacilityReport report) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ReportDetailPage(report: report),
      ),
    );
  }

  Future<void> _openCreateReport() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const CreateReportPage()),
    );
    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Laporan baru berhasil dikirim ke tim Sarpras'),
          backgroundColor: Color(0xFF0F766E),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  String _filterTitleText(ReportStatus? selected) {
    switch (selected) {
      case ReportStatus.pending:
        return 'Laporan Menunggu';
      case ReportStatus.inProgress:
        return 'Laporan Diproses';
      case ReportStatus.completed:
        return 'Laporan Selesai';
      case ReportStatus.rejected:
        return 'Laporan Ditolak';
      default:
        return 'Semua Laporan Terbaru';
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppStateProvider>();
    final stats = appState.stats;
    final reports = appState.filteredReports;

    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      body: SafeArea(
        bottom: false,
        child: appState.isLoading
            ? const Center(
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: Color(0xFF0F766E),
                ),
              )
            : _buildTabContent(appState, stats, reports),
      ),
      floatingActionButton: !appState.isAdmin
          ? FloatingActionButton.extended(
              onPressed: _openCreateReport,
              backgroundColor: const Color(0xFF0F766E),
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_a_photo_outlined),
              label: const Text(
                'Lapor Baru',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            )
          : null,
      bottomNavigationBar: _buildPremiumBottomNav(),
    );
  }

  Widget _buildTabContent(
    AppStateProvider appState,
    FacilityDashboardStats stats,
    List<FacilityReport> reports,
  ) {
    if (_currentNavIndex == 2) {
      return AnalyticsPage(
        reports: appState.visibleReports,
        stats: stats,
      );
    }
    if (_currentNavIndex == 3) {
      return _buildSettingsTab(appState);
    }

    final isDashboard = _currentNavIndex == 0;
    final visibleList = isDashboard
        ? reports.take(_dashboardMaxItems).toList()
        : reports.take(_reportsLimit).toList();
    final hasMoreInDashboard = isDashboard && reports.length > _dashboardMaxItems;
    final hasMoreInReports = !isDashboard && reports.length > _reportsLimit;

    return RefreshIndicator(
      onRefresh: appState.loadReports,
      color: const Color(0xFF0F766E),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          // Top App Bar
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
              child: _buildHeaderBar(appState),
            ),
          ),

          // Error Banner (5 Network States: Error + Retry)
          if (appState.errorMessage != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                child: _buildErrorBanner(
                  message: appState.errorMessage!,
                  onRetry: appState.loadReports,
                ),
              ),
            ),

          if (_currentNavIndex == 0) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _buildVibrantHeroCard(appState, stats),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 18)),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _buildVibrantStatusGrid(appState, stats),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 22)),
          ],

          if (_currentNavIndex == 1) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: appState.setSearchQuery,
                  decoration: InputDecoration(
                    hintText: 'Cari judul, kode tiket, atau lokasi...',
                    hintStyle: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF94A3B8),
                    ),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: Color(0xFF64748B),
                    ),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _searchCtrl.clear();
                              appState.setSearchQuery('');
                            },
                            icon: const Icon(Icons.close_rounded, size: 18),
                          )
                        : null,
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(
                        color: Color(0xFF0F766E),
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],

          // Section Heading
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            _currentNavIndex == 1
                                ? 'Semua Tiket Laporan'
                                : _filterTitleText(
                                    appState.selectedStatusFilter,
                                  ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0F172A),
                              letterSpacing: -0.3,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE2E8F0),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${reports.length}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF334155),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (appState.selectedStatusFilter != null)
                    GestureDetector(
                      onTap: appState.clearStatusFilter,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFCBD5E1)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Reset',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0F766E),
                              ),
                            ),
                            SizedBox(width: 4),
                            Icon(
                              Icons.refresh_rounded,
                              size: 14,
                              color: Color(0xFF0F766E),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          const SliverToBoxAdapter(child: SizedBox(height: 12)),

          // Reports List / Empty State
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 128),
            sliver: visibleList.isEmpty
                ? SliverToBoxAdapter(child: _buildEmptyState(appState.isAdmin))
                : SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        if (index == visibleList.length) {
                          if (hasMoreInDashboard) {
                            return Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFF0F766E),
                                  side: const BorderSide(color: Color(0xFF99F6E4)),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                ),
                                onPressed: () =>
                                    setState(() => _currentNavIndex = 1),
                                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                                label: Text(
                                  'Lihat Semua (${reports.length} Laporan)',
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                            );
                          }
                          if (hasMoreInReports) {
                            return Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFF0F766E),
                                  side: const BorderSide(color: Color(0xFF99F6E4)),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                ),
                                onPressed: () => setState(
                                  () => _reportsLimit += _reportsPageStep,
                                ),
                                icon: const Icon(Icons.expand_more_rounded, size: 20),
                                label: Text(
                                  'Muat Lebih Banyak (${reports.length - visibleList.length} tersisa)',
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                            );
                          }
                          return const SizedBox.shrink();
                        }
                        return _buildReportCard(visibleList[index]);
                      },
                      childCount: visibleList.length +
                          ((hasMoreInDashboard || hasMoreInReports) ? 1 : 0),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBanner({
    required String message,
    required VoidCallback onRetry,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: Color(0xFFDC2626)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 12.5,
                color: Color(0xFF991B1B),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            onPressed: onRetry,
            child: const Text(
              'Coba Lagi',
              style: TextStyle(
                color: Color(0xFFDC2626),
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderBar(AppStateProvider appState) {
    final user = appState.currentUser;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0F766E), Color(0xFF042F2E)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0F766E).withValues(alpha: 0.3),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.domain_verification_rounded,
                  color: Color(0xFF2DD4BF),
                  size: 26,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Flexible(
                          child: Text(
                            'SiLapor Sarpras',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0F172A),
                              letterSpacing: -0.4,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: appState.isAdmin
                                ? const Color(0xFF0F766E)
                                : const Color(0xFF0284C7),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            appState.isAdmin ? 'ADMIN' : 'MAHASISWA',
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      user?.displayLabel ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: IconButton(
            padding: EdgeInsets.zero,
            tooltip: 'Keluar',
            onPressed: appState.logout,
            icon: const Icon(
              Icons.logout_rounded,
              color: Color(0xFF334155),
              size: 20,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildVibrantHeroCard(
    AppStateProvider appState,
    FacilityDashboardStats stats,
  ) {
    final isAllSelected = appState.selectedStatusFilter == null;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: appState.clearStatusFilter,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [
                Color(0xFF042F2E),
                Color(0xFF0F766E),
                Color(0xFF0284C7),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isAllSelected
                  ? const Color(0xFF5EEAD4)
                  : Colors.white.withValues(alpha: 0.15),
              width: isAllSelected ? 2.0 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0F766E).withValues(alpha: 0.35),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: Color(0xFF2DD4BF),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 7),
                            Flexible(
                              child: Text(
                                'TOTAL TIKET LAPORAN',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.1,
                                  color: Colors.white.withValues(alpha: 0.85),
                                ),
                              ),
                            ),
                            if (isAllSelected) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF2DD4BF),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'SEMUA',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFF042F2E),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              '${stats.total}',
                              style: const TextStyle(
                                fontSize: 38,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                                letterSpacing: -1,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                'laporan aktif',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white.withValues(alpha: 0.8),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          'Penyelesaian',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.white.withValues(alpha: 0.75),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${stats.resolutionRate}%',
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF5EEAD4),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Distribusi Progres Tiket',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Colors.white.withValues(alpha: 0.9),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${stats.completed} dari ${stats.total} selesai',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF5EEAD4),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    height: 14,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.15),
                        width: 1,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: stats.total == 0
                          ? const SizedBox.shrink()
                          : Row(
                              children: [
                                if (stats.completed > 0)
                                  Expanded(
                                    flex: stats.completed,
                                    child: Container(
                                      color: const Color(0xFF10B981),
                                    ),
                                  ),
                                if (stats.inProgress > 0)
                                  Expanded(
                                    flex: stats.inProgress,
                                    child: Container(
                                      color: const Color(0xFF38BDF8),
                                    ),
                                  ),
                                if (stats.pending > 0)
                                  Expanded(
                                    flex: stats.pending,
                                    child: Container(
                                      color: const Color(0xFFFBBF24),
                                    ),
                                  ),
                                if (stats.rejected > 0)
                                  Expanded(
                                    flex: stats.rejected,
                                    child: Container(
                                      color: const Color(0xFFF87171),
                                    ),
                                  ),
                              ],
                            ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    children: [
                      _buildMiniLegend(
                        const Color(0xFF10B981),
                        'Selesai (${stats.completed})',
                      ),
                      _buildMiniLegend(
                        const Color(0xFF38BDF8),
                        'Diproses (${stats.inProgress})',
                      ),
                      _buildMiniLegend(
                        const Color(0xFFFBBF24),
                        'Menunggu (${stats.pending})',
                      ),
                      _buildMiniLegend(
                        const Color(0xFFF87171),
                        'Ditolak (${stats.rejected})',
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMiniLegend(Color color, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: Colors.white.withValues(alpha: 0.85),
          ),
        ),
      ],
    );
  }

  Widget _buildVibrantStatusGrid(
    AppStateProvider appState,
    FacilityDashboardStats stats,
  ) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildColorfulCard(
                appState: appState,
                status: ReportStatus.pending,
                label: 'Menunggu',
                count: stats.pending,
                icon: Icons.hourglass_top_rounded,
                primaryColor: const Color(0xFFD97706),
                bgColors: const [Color(0xFFFFFBEB), Color(0xFFFEF3C7)],
                borderColor: const Color(0xFFFDE68A),
                iconBgColor: const Color(0xFFFDE68A),
                glowColor: const Color(0xFFF59E0B),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildColorfulCard(
                appState: appState,
                status: ReportStatus.inProgress,
                label: 'Diproses',
                count: stats.inProgress,
                icon: Icons.build_circle_rounded,
                primaryColor: const Color(0xFF0284C7),
                bgColors: const [Color(0xFFF0F9FF), Color(0xFFE0F2FE)],
                borderColor: const Color(0xFFBAE6FD),
                iconBgColor: const Color(0xFFBAE6FD),
                glowColor: const Color(0xFF0284C7),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _buildColorfulCard(
                appState: appState,
                status: ReportStatus.completed,
                label: 'Selesai',
                count: stats.completed,
                icon: Icons.check_circle_rounded,
                primaryColor: const Color(0xFF059669),
                bgColors: const [Color(0xFFECFDF5), Color(0xFFD1FAE5)],
                borderColor: const Color(0xFFA7F3D0),
                iconBgColor: const Color(0xFFA7F3D0),
                glowColor: const Color(0xFF10B981),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildColorfulCard(
                appState: appState,
                status: ReportStatus.rejected,
                label: 'Ditolak',
                count: stats.rejected,
                icon: Icons.cancel_rounded,
                primaryColor: const Color(0xFFDC2626),
                bgColors: const [Color(0xFFFEF2F2), Color(0xFFFEE2E2)],
                borderColor: const Color(0xFFFECACA),
                iconBgColor: const Color(0xFFFECACA),
                glowColor: const Color(0xFFEF4444),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildColorfulCard({
    required AppStateProvider appState,
    required ReportStatus status,
    required String label,
    required int count,
    required IconData icon,
    required Color primaryColor,
    required List<Color> bgColors,
    required Color borderColor,
    required Color iconBgColor,
    required Color glowColor,
  }) {
    final isSelected = appState.selectedStatusFilter == status;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => appState.setStatusFilter(status),
        borderRadius: BorderRadius.circular(22),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isSelected
                  ? [primaryColor, primaryColor.withValues(alpha: 0.88)]
                  : bgColors,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: isSelected ? Colors.white : borderColor,
              width: isSelected ? 2.0 : 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: isSelected
                    ? glowColor.withValues(alpha: 0.38)
                    : primaryColor.withValues(alpha: 0.08),
                blurRadius: isSelected ? 16 : 8,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? Colors.white.withValues(alpha: 0.22)
                          : iconBgColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      icon,
                      color: isSelected ? Colors.white : primaryColor,
                      size: 22,
                    ),
                  ),
                  if (isSelected)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'AKTIF',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          color: primaryColor,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                '$count',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: isSelected ? Colors.white : const Color(0xFF0F172A),
                  letterSpacing: -0.6,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: isSelected
                      ? Colors.white.withValues(alpha: 0.95)
                      : primaryColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildReportCard(FacilityReport report) {
    Color badgeBg;
    Color badgeText;
    Color badgeBorder;
    Color statusStripColor;

    switch (report.status) {
      case ReportStatus.pending:
        badgeBg = const Color(0xFFFEF3C7);
        badgeText = const Color(0xFFB45309);
        badgeBorder = const Color(0xFFFDE68A);
        statusStripColor = const Color(0xFFF59E0B);
        break;
      case ReportStatus.inProgress:
        badgeBg = const Color(0xFFE0F2FE);
        badgeText = const Color(0xFF0284C7);
        badgeBorder = const Color(0xFFBAE6FD);
        statusStripColor = const Color(0xFF0284C7);
        break;
      case ReportStatus.completed:
        badgeBg = const Color(0xFFD1FAE5);
        badgeText = const Color(0xFF059669);
        badgeBorder = const Color(0xFFA7F3D0);
        statusStripColor = const Color(0xFF10B981);
        break;
      case ReportStatus.rejected:
        badgeBg = const Color(0xFFFEE2E2);
        badgeText = const Color(0xFFDC2626);
        badgeBorder = const Color(0xFFFECACA);
        statusStripColor = const Color(0xFFEF4444);
        break;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 5, color: statusStripColor),
              Expanded(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _openReportDetail(report),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(13),
                            child: Container(
                              width: 68,
                              height: 68,
                              color: const Color(0xFFF1F5F9),
                              child: report.imageUrl.isEmpty
                                  ? const Icon(
                                      Icons.image_outlined,
                                      color: Color(0xFF94A3B8),
                                      size: 26,
                                    )
                                  : Image.network(
                                      report.imageUrl,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => const Icon(
                                        Icons.image_outlined,
                                        color: Color(0xFF94A3B8),
                                        size: 26,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFCCFBF1),
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                      child: Text(
                                        report.code,
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF0F766E),
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: badgeBg,
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                          color: badgeBorder,
                                          width: 0.8,
                                        ),
                                      ),
                                      child: Text(
                                        report.status.label,
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          color: badgeText,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  report.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.location_on_rounded,
                                      size: 13,
                                      color: Color(0xFF0F766E),
                                    ),
                                    const SizedBox(width: 3),
                                    Expanded(
                                      child: Text(
                                        report.location,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Color(0xFF64748B),
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        report.category,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF334155),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    const Text(
                                      '•',
                                      style:
                                          TextStyle(color: Color(0xFF94A3B8)),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      report.timeAgo,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Color(0xFF94A3B8),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSettingsTab(AppStateProvider appState) {
    final user = appState.currentUser;
    final config = appState.config;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Pengaturan & Integrasi',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: Color(0xFF0F172A),
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      user?.name ?? '-',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: user == null
                        ? null
                        : () => _showEditProfileSheet(appState, user),
                    icon: const Icon(Icons.edit_outlined, size: 17),
                    label: const Text(
                      'Edit Profil',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              _profileInfoRow(
                appState.isAdmin ? 'NIP / ID Petugas' : 'NIM',
                user?.identifier.isNotEmpty == true ? user!.identifier : '-',
              ),
              const SizedBox(height: 6),
              _profileInfoRow(
                appState.isAdmin ? 'Unit / Bagian' : 'Program Studi',
                user?.department.isNotEmpty == true ? user!.department : '-',
              ),
              const SizedBox(height: 6),
              _profileInfoRow(
                'No. HP',
                user?.phone.isNotEmpty == true ? user!.phone : '-',
              ),
              const SizedBox(height: 6),
              _profileInfoRow('Email (Tetap)', user?.email ?? '-'),
              const SizedBox(height: 10),
              Chip(
                label: Text(
                  appState.isAdmin
                      ? 'Hak Akses: Admin / Petugas Sarpras'
                      : 'Hak Akses: Mahasiswa Pelapor',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F766E),
                  ),
                ),
                backgroundColor: const Color(0xFFF0FDFA),
                side: const BorderSide(color: Color(0xFF99F6E4)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _buildIntegrationStatusTile(
          icon: Icons.local_fire_department_outlined,
          title: 'Cloud Firestore & Firebase Auth',
          subtitle: config.isFirestoreConfigured && config.isFirebaseAuthConfigured
              ? 'Terhubung (${config.firebaseProjectId})'
              : 'Belum dikonfigurasi — isi .env.json',
          active:
              config.isFirestoreConfigured && config.isFirebaseAuthConfigured,
        ),
        const SizedBox(height: 10),
        _buildIntegrationStatusTile(
          icon: Icons.cloud_upload_outlined,
          title: 'Cloudinary Media Upload',
          subtitle: config.isCloudinaryConfigured
              ? 'Terhubung (${config.cloudinaryCloudName})'
              : 'Belum dikonfigurasi — isi .env.json',
          active: config.isCloudinaryConfigured,
        ),
        const SizedBox(height: 22),
        SizedBox(
          height: 48,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              elevation: 0,
            ),
            onPressed: appState.logout,
            icon: const Icon(Icons.logout_rounded),
            label: const Text(
              'Keluar Akun',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ),
      ],
    );
  }

  Widget _profileInfoRow(String label, String value) {
    return Row(
      children: [
        SizedBox(
          width: 115,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0F172A),
            ),
          ),
        ),
      ],
    );
  }

  void _showEditProfileSheet(AppStateProvider appState, AuthUser user) {
    final nameCtrl = TextEditingController(text: user.name);
    final idCtrl = TextEditingController(text: user.identifier);
    final deptCtrl = TextEditingController(text: user.department);
    final phoneCtrl = TextEditingController(text: user.phone);
    bool saving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: const EdgeInsets.fromLTRB(22, 14, 22, 26),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFCBD5E1),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Edit Profil Akun',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Email (${user.email}) & password tidak dapat diubah di sini.',
                    style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: nameCtrl,
                    maxLength: 80,
                    decoration: const InputDecoration(
                      counterText: '',
                      labelText: 'Nama Lengkap',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: idCtrl,
                    maxLength: 25,
                    decoration: InputDecoration(
                      counterText: '',
                      labelText: appState.isAdmin ? 'NIP / ID Petugas' : 'NIM',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: deptCtrl,
                    maxLength: 60,
                    decoration: InputDecoration(
                      counterText: '',
                      labelText:
                          appState.isAdmin ? 'Unit / Bagian' : 'Program Studi',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: phoneCtrl,
                    maxLength: 16,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      counterText: '',
                      labelText: 'No. HP',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 46,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0F766E),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: saving
                          ? null
                          : () async {
                              final messenger = ScaffoldMessenger.of(context);
                              setModalState(() => saving = true);
                              try {
                                await appState.updateUserProfile(
                                  name: nameCtrl.text,
                                  identifier: idCtrl.text,
                                  department: deptCtrl.text,
                                  phone: phoneCtrl.text,
                                );
                                if (!ctx.mounted) return;
                                Navigator.pop(ctx);
                                messenger.showSnackBar(
                                  const SnackBar(
                                    content: Text('Profil berhasil diperbarui di Firestore.'),
                                    backgroundColor: Color(0xFF0F766E),
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                              } catch (e) {
                                setModalState(() => saving = false);
                                messenger.showSnackBar(
                                  SnackBar(
                                    content: Text('$e'),
                                    backgroundColor: const Color(0xFFDC2626),
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                              }
                            },
                      child: Text(
                        saving ? 'Menyimpan...' : 'Simpan Perubahan',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildIntegrationStatusTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool active,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: active
                  ? const Color(0xFFECFDF5)
                  : const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              color: active
                  ? const Color(0xFF059669)
                  : const Color(0xFFDC2626),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(bool isAdmin) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.inbox_outlined,
              size: 34,
              color: Color(0xFF94A3B8),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Belum ada laporan fasilitas',
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF334155),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isAdmin
                ? 'Laporan masuk dari mahasiswa akan tampil secara otomatis di sini.'
                : 'Tekan tombol Lapor Baru di bawah untuk membuat laporan kerusakan.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }

  Widget _buildPremiumBottomNav() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(top: BorderSide(color: Color(0xFFE2E8F0))),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildNavItem(0, Icons.grid_view_rounded, 'Dashboard'),
              _buildNavItem(1, Icons.assignment_outlined, 'Laporan'),
              _buildNavItem(2, Icons.insights_rounded, 'Analitik'),
              _buildNavItem(3, Icons.manage_accounts_outlined, 'Pengaturan'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(int index, IconData icon, String label) {
    final isSelected = _currentNavIndex == index;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _currentNavIndex = index),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                color: isSelected
                    ? const Color(0xFF0F766E)
                    : const Color(0xFF94A3B8),
                size: 23,
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected
                      ? const Color(0xFF0F766E)
                      : const Color(0xFF94A3B8),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
