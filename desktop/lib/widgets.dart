import 'package:flutter/material.dart';
import 'models.dart';

class DailyStackedBarChart extends StatelessWidget {
  final List<Map<String, dynamic>> daily;
  final Color muted;
  const DailyStackedBarChart({super.key, required this.daily, required this.muted});

  @override
  Widget build(BuildContext context) {
    final pts = daily.length > 14 ? daily.sublist(daily.length - 14) : daily;
    if (pts.isEmpty) {
      return Text('No daily chart points synced yet.', style: TextStyle(color: muted, fontSize: 13));
    }
    return Column(
      children: [
        SizedBox(
          height: 150,
          width: double.infinity,
          child: CustomPaint(painter: _StackedChartPainter(pts)),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: pts.map((d) => Text('${d['label'] ?? d['date'] ?? ''}'.split(' ').last, style: TextStyle(color: muted, fontSize: 10))).toList(),
        ),
      ],
    );
  }
}

class _StackedChartPainter extends CustomPainter {
  final List<Map<String, dynamic>> pts;
  _StackedChartPainter(this.pts);

  @override
  void paint(Canvas canvas, Size size) {
    double maxTotal = 0.5;
    for (final d in pts) {
      double tot = 0;
      for (final pl in kPlatforms) {
        tot += double.tryParse('${d[pl.id] ?? 0}') ?? 0;
      }
      if (tot > maxTotal) maxTotal = tot;
    }
    final slotW = size.width / pts.length;
    final barW = (slotW * 0.52).clamp(10.0, 34.0);
    for (int i = 0; i < pts.length; i++) {
      final d = pts[i];
      final x = i * slotW + (slotW - barW) / 2;
      double bottom = size.height;
      for (final pl in kPlatforms) {
        final v = double.tryParse('${d[pl.id] ?? 0}') ?? 0;
        if (v > 0) {
          final h = ((v / maxTotal) * (size.height - 8)).clamp(3.0, size.height);
          canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromLTWH(x, bottom - h, barW, h), const Radius.circular(4)),
            Paint()..color = pl.color,
          );
          bottom -= h;
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _StackedChartPainter old) => old.pts != pts;
}

class SeoScorePill extends StatelessWidget {
  final String title;
  final List<String> keywords;
  const SeoScorePill({super.key, required this.title, required this.keywords});

  @override
  Widget build(BuildContext context) {
    final sc = computeSeoScore(title, keywords);
    final col = sc >= 75 ? const Color(0xFF10B981) : (sc >= 45 ? const Color(0xFFF59E0B) : const Color(0xFFEF4444));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: col.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(999)),
      child: Text('SEO $sc% · ${keywords.length} kw', style: TextStyle(color: col, fontSize: 11, fontWeight: FontWeight.w800)),
    );
  }
}
