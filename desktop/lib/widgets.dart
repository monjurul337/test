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

class PlatformLogoIcon extends StatelessWidget {
  final String platformId;
  final double size;
  const PlatformLogoIcon({super.key, required this.platformId, this.size = 20});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _PlatformLogoPainter(platformId.toLowerCase())),
    );
  }
}

class _PlatformLogoPainter extends CustomPainter {
  final String id;
  _PlatformLogoPainter(this.id);

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 24.0;
    final sy = size.height / 24.0;
    canvas.save();
    canvas.scale(sx, sy);

    final bgColor = switch (id) {
      'adobe' => const Color(0xFF00005B),
      'shutterstock' => const Color(0xFFEE2B24),
      'pond5' => const Color(0xFF7C3AED),
      'freepik' => const Color(0xFF1273EB),
      'vecteezy' => const Color(0xFFFF7900),
      'istock' => const Color(0xFF00875A),
      _ => const Color(0xFF33333D),
    };

    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 24, 24), const Radius.circular(6)),
      Paint()..color = bgColor,
    );

    final fgPaint = Paint()..color = id == 'adobe' ? const Color(0xFFFF3366) : Colors.white;

    if (id == 'adobe') {
      final p1 = Path()
        ..moveTo(5.5, 18.5)
        ..lineTo(10.3, 6.5)
        ..lineTo(13.7, 6.5)
        ..lineTo(18.5, 18.5)
        ..lineTo(15.3, 18.5)
        ..lineTo(12.0, 10.2)
        ..lineTo(8.7, 18.5)
        ..close();
      final p2 = Path()
        ..moveTo(10.4, 14.8)
        ..lineTo(13.6, 14.8)
        ..lineTo(14.5, 17.2)
        ..lineTo(9.5, 17.2)
        ..close();
      canvas.drawPath(p1, fgPaint);
      canvas.drawPath(p2, fgPaint);
    } else if (id == 'shutterstock') {
      final p1 = Path()
        ..moveTo(6.5, 11.5)
        ..lineTo(6.5, 8.5)
        ..cubicTo(6.5, 7.4, 7.4, 6.5, 8.5, 6.5)
        ..lineTo(11.5, 6.5)
        ..lineTo(11.5, 9.0)
        ..lineTo(9.0, 9.0)
        ..lineTo(9.0, 11.5)
        ..close();
      final p2 = Path()
        ..moveTo(17.5, 12.5)
        ..lineTo(17.5, 15.5)
        ..cubicTo(17.5, 16.6, 16.6, 17.5, 15.5, 17.5)
        ..lineTo(12.5, 17.5)
        ..lineTo(12.5, 15.0)
        ..lineTo(15.0, 15.0)
        ..lineTo(15.0, 12.5)
        ..close();
      canvas.drawPath(p1, fgPaint);
      canvas.drawPath(p2, fgPaint);
    } else if (id == 'pond5') {
      final p = Path()
        ..moveTo(7.5, 7.0)
        ..lineTo(16.5, 7.0)
        ..lineTo(16.5, 9.6)
        ..lineTo(10.3, 9.6)
        ..lineTo(10.3, 11.2)
        ..lineTo(14.2, 11.2)
        ..cubicTo(16.1, 11.2, 17.3, 12.4, 17.3, 14.2)
        ..cubicTo(17.3, 16.1, 15.9, 17.4, 13.7, 17.4)
        ..lineTo(7.5, 17.4)
        ..lineTo(7.5, 14.8)
        ..lineTo(13.3, 14.8)
        ..cubicTo(14.1, 14.8, 14.6, 14.4, 14.6, 13.8)
        ..cubicTo(14.6, 13.2, 14.1, 12.8, 13.3, 12.8)
        ..lineTo(7.5, 12.8)
        ..close();
      canvas.drawPath(p, fgPaint);
    } else if (id == 'freepik') {
      final p1 = Path()
        ..moveTo(5.5, 15.5)
        ..lineTo(7.2, 9.2)
        ..lineTo(10.5, 12.0)
        ..lineTo(12.0, 7.5)
        ..lineTo(13.5, 12.0)
        ..lineTo(16.8, 9.2)
        ..lineTo(18.5, 15.5)
        ..close();
      final p2 = Path()
        ..moveTo(6.5, 17.0)
        ..lineTo(17.5, 17.0)
        ..lineTo(17.5, 18.6)
        ..lineTo(6.5, 18.6)
        ..close();
      canvas.drawPath(p1, fgPaint);
      canvas.drawPath(p2, fgPaint);
    } else if (id == 'vecteezy') {
      final p = Path()
        ..moveTo(6.2, 7.2)
        ..lineTo(9.3, 7.2)
        ..lineTo(12.0, 14.4)
        ..lineTo(14.7, 7.2)
        ..lineTo(17.8, 7.2)
        ..lineTo(13.4, 17.6)
        ..lineTo(10.6, 17.6)
        ..close();
      canvas.drawPath(p, fgPaint);
    } else if (id == 'istock') {
      canvas.drawCircle(const Offset(8.0, 7.5), 1.4, fgPaint);
      canvas.drawRRect(
        RRect.fromRectAndRadius(const Rect.fromLTWH(6.8, 10.2, 2.4, 7.4), const Radius.circular(1.0)),
        fgPaint,
      );
      final p = Path()
        ..moveTo(12.2, 15.2)
        ..cubicTo(12.7, 15.9, 13.7, 16.3, 14.8, 16.3)
        ..cubicTo(15.9, 16.3, 16.6, 15.8, 16.6, 15.1)
        ..cubicTo(16.6, 14.4, 15.9, 14.1, 14.4, 13.8)
        ..cubicTo(12.6, 13.4, 11.4, 12.6, 11.4, 11.1)
        ..cubicTo(11.4, 9.5, 12.9, 8.5, 14.8, 8.5)
        ..cubicTo(16.4, 8.5, 17.6, 9.1, 18.3, 10.0)
        ..lineTo(16.9, 11.2)
        ..cubicTo(16.4, 10.6, 15.6, 10.3, 14.7, 10.3)
        ..cubicTo(13.8, 10.3, 13.3, 10.7, 13.3, 11.2)
        ..cubicTo(13.3, 11.8, 13.9, 12.1, 15.4, 12.4)
        ..cubicTo(17.3, 12.8, 18.6, 13.5, 18.6, 15.1)
        ..cubicTo(18.6, 16.9, 17.0, 18.0, 14.7, 18.0)
        ..cubicTo(13.0, 18.0, 11.6, 17.3, 10.8, 16.2)
        ..close();
      canvas.drawPath(p, fgPaint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PlatformLogoPainter old) => old.id != id;
}
