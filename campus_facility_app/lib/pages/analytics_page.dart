import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../models/facility_report.dart';

class AnalyticsPage extends StatelessWidget {
  final List<FacilityReport> reports;
  final FacilityDashboardStats stats;

  const AnalyticsPage({
    super.key,
    required this.reports,
    required this.stats,
  });

  @override
  Widget build(BuildContext context) {
    if (reports.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Analitik Fasilitas',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Ringkasan visual otomatis dari data laporan Firestore.',
            style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: const Column(
              children: [
                Icon(Icons.insights_rounded, size: 40, color: Color(0xFF94A3B8)),
                SizedBox(height: 12),
                Text(
                  'Belum ada data untuk dianalisis',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF334155),
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Grafik donat, tren harian, dan kategori akan muncul otomatis setelah ada laporan masuk.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final categoryCounts = _countBy(reports.map((r) => r.category));
    final locationCounts = _countBy(reports.map((r) => r.location));
    final trendPoints = _buildTrendPoints(reports);

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 110),
      children: [
        const Text(
          'Analitik Fasilitas',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: Color(0xFF0F172A),
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Evaluasi tren laporan, proporsi status, dan kategori terbanyak.',
          style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
        ),
        const SizedBox(height: 18),

        // 1. Grafik Donat Proporsi Status
        _buildDonutCard(stats),
        const SizedBox(height: 16),

        // 2. Grafik Garis Tren Laporan Masuk
        _buildLineTrendCard(trendPoints),
        const SizedBox(height: 16),

        // 3. Grafik Batang Horizontal Kategori Kerusakan
        _buildHorizontalBarCard(
          title: 'Kategori Kerusakan Terbanyak',
          icon: Icons.category_outlined,
          entries: categoryCounts,
          total: reports.length,
          barColor: const Color(0xFF0F766E),
        ),
        const SizedBox(height: 16),

        // 4. Top Lokasi / Gedung Bermasalah
        _buildHorizontalBarCard(
          title: 'Lokasi Paling Sering Dilaporkan',
          icon: Icons.location_on_outlined,
          entries: locationCounts.take(5).toList(),
          total: reports.length,
          barColor: const Color(0xFF0284C7),
        ),
      ],
    );
  }

  Widget _buildDonutCard(FacilityDashboardStats stats) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.donut_large_rounded, size: 19, color: Color(0xFF0F766E)),
              SizedBox(width: 8),
              Text(
                'Proporsi Status Laporan',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F172A),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              SizedBox(
                width: 120,
                height: 120,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: const Size(120, 120),
                      painter: _DonutChartPainter(stats: stats),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${stats.resolutionRate}%',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const Text(
                          'Selesai',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFF64748B),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  children: [
                    _legendRow(const Color(0xFF10B981), 'Selesai', stats.completed, stats.total),
                    const SizedBox(height: 8),
                    _legendRow(const Color(0xFF38BDF8), 'Diproses', stats.inProgress, stats.total),
                    const SizedBox(height: 8),
                    _legendRow(const Color(0xFFF59E0B), 'Menunggu', stats.pending, stats.total),
                    const SizedBox(height: 8),
                    _legendRow(const Color(0xFFEF4444), 'Ditolak', stats.rejected, stats.total),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legendRow(Color color, String label, int count, int total) {
    final pct = total == 0 ? 0 : ((count / total) * 100).round();
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFF334155),
            ),
          ),
        ),
        Text(
          '$count ($pct%)',
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: Color(0xFF0F172A),
          ),
        ),
      ],
    );
  }

  Widget _buildLineTrendCard(List<({String label, int count})> points) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.show_chart_rounded, size: 20, color: Color(0xFF0284C7)),
              SizedBox(width: 8),
              Text(
                'Tren Laporan Masuk',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F172A),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 130,
            width: double.infinity,
            child: CustomPaint(
              painter: _LineChartPainter(points: points),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: points
                .map(
                  (p) => Flexible(
                    child: Text(
                      '${p.label} (${p.count})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildHorizontalBarCard({
    required String title,
    required IconData icon,
    required List<MapEntry<String, int>> entries,
    required int total,
    required Color barColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 19, color: barColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...entries.map((entry) {
            final ratio = total == 0 ? 0.0 : entry.value / total;
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          entry.key,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF334155),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${entry.value} tiket',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 8,
                      backgroundColor: const Color(0xFFF1F5F9),
                      color: barColor,
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  List<MapEntry<String, int>> _countBy(Iterable<String> keys) {
    final counts = <String, int>{};
    for (final k in keys) {
      final label = k.trim().isEmpty ? 'Lainnya' : k.trim();
      counts[label] = (counts[label] ?? 0) + 1;
    }
    final list = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return list;
  }

  List<({String label, int count})> _buildTrendPoints(List<FacilityReport> items) {
    final byDate = <String, int>{};
    for (final r in items) {
      final datePart = r.createdAtLabel.split(',').first.trim();
      final label = datePart.isEmpty ? 'Hari ini' : datePart;
      byDate[label] = (byDate[label] ?? 0) + 1;
    }
    return byDate.entries
        .take(5)
        .map((e) => (label: e.key, count: e.value))
        .toList();
  }
}

class _DonutChartPainter extends CustomPainter {
  final FacilityDashboardStats stats;
  _DonutChartPainter({required this.stats});

  @override
  void paint(Canvas canvas, Size size) {
    final total = stats.total;
    final rect = Offset.zero & size;
    final strokeWidth = 16.0;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt;

    if (total == 0) {
      paint.color = const Color(0xFFE2E8F0);
      canvas.drawArc(rect.deflate(strokeWidth / 2), 0, math.pi * 2, false, paint);
      return;
    }

    final segments = [
      (count: stats.completed, color: const Color(0xFF10B981)),
      (count: stats.inProgress, color: const Color(0xFF38BDF8)),
      (count: stats.pending, color: const Color(0xFFF59E0B)),
      (count: stats.rejected, color: const Color(0xFFEF4444)),
    ];

    double startAngle = -math.pi / 2;
    for (final seg in segments) {
      if (seg.count <= 0) continue;
      final sweep = (seg.count / total) * math.pi * 2;
      paint.color = seg.color;
      canvas.drawArc(
        rect.deflate(strokeWidth / 2),
        startAngle,
        sweep,
        false,
        paint,
      );
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutChartPainter oldDelegate) =>
      oldDelegate.stats.total != stats.total ||
      oldDelegate.stats.completed != stats.completed;
}

class _LineChartPainter extends CustomPainter {
  final List<({String label, int count})> points;
  _LineChartPainter({required this.points});

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = const Color(0xFFF1F5F9)
      ..strokeWidth = 1;
    for (int i = 0; i <= 3; i++) {
      final y = (size.height / 3) * i;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    if (points.isEmpty) return;

    final maxVal = points.map((p) => p.count).reduce(math.max).clamp(1, 999999);
    final coords = <Offset>[];
    for (int i = 0; i < points.length; i++) {
      final x = points.length == 1
          ? size.width / 2
          : (i / (points.length - 1)) * (size.width - 24) + 12;
      final normY = points[i].count / maxVal;
      final y = size.height - 14 - (normY * (size.height - 28));
      coords.add(Offset(x, y));
    }

    if (coords.length > 1) {
      final linePaint = Paint()
        ..color = const Color(0xFF0284C7)
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;

      final path = Path()..moveTo(coords.first.dx, coords.first.dy);
      for (int i = 1; i < coords.length; i++) {
        path.lineTo(coords[i].dx, coords[i].dy);
      }
      canvas.drawPath(path, linePaint);
    }

    final dotFill = Paint()..color = const Color(0xFF0F766E);
    final dotStroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;

    for (final c in coords) {
      canvas.drawCircle(c, 5.5, dotFill);
      canvas.drawCircle(c, 5.5, dotStroke);
    }
  }

  @override
  bool shouldRepaint(covariant _LineChartPainter oldDelegate) =>
      oldDelegate.points != points;
}
