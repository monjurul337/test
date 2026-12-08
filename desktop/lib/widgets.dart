import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'models.dart';

class DhakaOrbitalClockWidget extends StatelessWidget {
  final DateTime nowDhaka;
  final Color gold;
  const DhakaOrbitalClockWidget({super.key, required this.nowDhaka, required this.gold});

  @override
  Widget build(BuildContext context) {
    final hh = (nowDhaka.hour % 12 == 0 ? 12 : nowDhaka.hour % 12).toString().padLeft(2, '0');
    final mm = nowDhaka.minute.toString().padLeft(2, '0');
    final ap = nowDhaka.hour >= 12 ? 'PM' : 'AM';
    return SizedBox(
      width: 108,
      height: 108,
      child: CustomPaint(
        painter: _OrbitalClockPainter(
          secFrac: nowDhaka.second / 60.0,
          minFrac: nowDhaka.minute / 60.0,
          gold: gold,
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('$hh:$mm', style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
              Text(ap, style: TextStyle(color: gold, fontSize: 10, fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      ),
    );
  }
}

class _OrbitalClockPainter extends CustomPainter {
  final double secFrac;
  final double minFrac;
  final Color gold;
  _OrbitalClockPainter({required this.secFrac, required this.minFrac, required this.gold});

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r1 = size.width / 2 - 5;
    final r2 = size.width / 2 - 13;

    canvas.drawCircle(c, r1, Paint()..color = const Color(0x28FFC928)..style = PaintingStyle.stroke..strokeWidth = 3.2);
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r1),
      -math.pi / 2,
      math.max(0.15, secFrac * 2 * math.pi),
      false,
      Paint()..color = gold..style = PaintingStyle.stroke..strokeWidth = 3.2..strokeCap = StrokeCap.round,
    );

    canvas.drawCircle(c, r2, Paint()..color = const Color(0x22FFFFFF)..style = PaintingStyle.stroke..strokeWidth = 2.2);
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r2),
      -math.pi / 2,
      math.max(0.2, minFrac * 2 * math.pi),
      false,
      Paint()..color = const Color(0xFFFFE082)..style = PaintingStyle.stroke..strokeWidth = 2.2..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _OrbitalClockPainter old) => old.secFrac != secFrac || old.minFrac != minFrac;
}

class DailyStackedBarChart extends StatelessWidget {
  final List<Map<String, dynamic>> daily;
  final Color muted;
  final String filterSite;
  const DailyStackedBarChart({super.key, required this.daily, required this.muted, this.filterSite = 'all'});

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
          child: CustomPaint(painter: _StackedChartPainter(pts, filterSite)),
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
  final String filterSite;
  _StackedChartPainter(this.pts, this.filterSite);

  @override
  void paint(Canvas canvas, Size size) {
    final activePl = filterSite == 'all' ? kPlatforms : kPlatforms.where((p) => p.id == filterSite).toList();
    double maxTotal = 0.5;
    for (final d in pts) {
      double tot = 0;
      for (final pl in activePl) {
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
      for (final pl in activePl) {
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
  bool shouldRepaint(covariant _StackedChartPainter old) => old.pts != pts || old.filterSite != filterSite;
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

class PlatformLogoIcon extends StatelessWidget {
  final String platformId;
  final double size;
  const PlatformLogoIcon({super.key, required this.platformId, this.size = 22});

  @override
  Widget build(BuildContext context) {
    final id = platformId.toLowerCase();
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.24),
      child: Image.asset(
        'assets/logos/$id.png',
        width: size,
        height: size,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.high,
        errorBuilder: (_, __, ___) => SizedBox(width: size, height: size),
      ),
    );
  }
}
