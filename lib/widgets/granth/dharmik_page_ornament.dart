import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Paints authentic Indian temple manuscript (Pothi) golden ornaments:
/// - Subtle sacred 16-petal lotus mandala watermark in the center
/// - Ornate double golden border with temple corner lotus filigree
/// - Delicate scalloped temple toran arch along the top & bottom
class DharmikPageOrnamentPainter extends CustomPainter {
  final Color goldColor;
  final Color deepGoldColor;

  const DharmikPageOrnamentPainter({
    this.goldColor = const Color(0xFFD4AF37),
    this.deepGoldColor = const Color(0xFFB87324),
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Subtle Sacred Lotus Mandala Watermark in center (very soft so text stays crisp)
    final center = Offset(w / 2, h / 2);
    final mandalaR = math.min(w, h) * 0.34;
    final watermarkPaint = Paint()
      ..color = goldColor.withValues(alpha: 0.065)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;

    canvas.drawCircle(center, mandalaR, watermarkPaint);
    canvas.drawCircle(center, mandalaR * 0.72, watermarkPaint);
    canvas.drawCircle(center, mandalaR * 0.42, watermarkPaint);
    canvas.drawCircle(center, mandalaR * 0.16, watermarkPaint);

    // 16 lotus petals radiating from center
    const int petals = 16;
    for (int i = 0; i < petals; i++) {
      final angle = (2 * math.pi * i) / petals;
      final tip = Offset(
        center.dx + math.cos(angle) * mandalaR,
        center.dy + math.sin(angle) * mandalaR,
      );
      final leftCtrl = Offset(
        center.dx + math.cos(angle - 0.16) * (mandalaR * 0.65),
        center.dy + math.sin(angle - 0.16) * (mandalaR * 0.65),
      );
      final rightCtrl = Offset(
        center.dx + math.cos(angle + 0.16) * (mandalaR * 0.65),
        center.dy + math.sin(angle + 0.16) * (mandalaR * 0.65),
      );
      final base = Offset(
        center.dx + math.cos(angle) * (mandalaR * 0.28),
        center.dy + math.sin(angle) * (mandalaR * 0.28),
      );

      final path = Path()
        ..moveTo(base.dx, base.dy)
        ..quadraticBezierTo(leftCtrl.dx, leftCtrl.dy, tip.dx, tip.dy)
        ..quadraticBezierTo(rightCtrl.dx, rightCtrl.dy, base.dx, base.dy);
      canvas.drawPath(path, watermarkPaint);
    }

    // 2. Ornate Temple Corner Filigree on all 4 corners
    final cornerPaint = Paint()
      ..color = deepGoldColor.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;

    final cornerFill = Paint()
      ..color = goldColor.withValues(alpha: 0.25)
      ..style = PaintingStyle.fill;

    void drawCorner(Offset origin, double sx, double sy) {
      final p = Path()
        ..moveTo(origin.dx + sx * 26, origin.dy + sy * 4)
        ..quadraticBezierTo(
          origin.dx + sx * 10,
          origin.dy + sy * 4,
          origin.dx + sx * 4,
          origin.dy + sy * 10,
        )
        ..lineTo(origin.dx + sx * 4, origin.dy + sy * 26);
      canvas.drawPath(p, cornerPaint);

      // Small golden corner lotus bud
      final budCenter = Offset(origin.dx + sx * 11, origin.dy + sy * 11);
      canvas.drawCircle(budCenter, 3.2, cornerFill);
      canvas.drawCircle(budCenter, 3.2, cornerPaint..strokeWidth = 0.9);
      cornerPaint.strokeWidth = 1.4;
    }

    drawCorner(const Offset(4, 4), 1, 1);
    drawCorner(Offset(w - 4, 4), -1, 1);
    drawCorner(Offset(4, h - 4), 1, -1);
    drawCorner(Offset(w - 4, h - 4), -1, -1);

    // 3. Delicate Temple Toran (Scalloped Golden Arch) along top & bottom edges
    final toranPaint = Paint()
      ..color = goldColor.withValues(alpha: 0.38)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    final int archCount = math.max(8, (w / 32).floor());
    final double archW = (w - 48) / archCount;
    for (int i = 0; i < archCount; i++) {
      final x1 = 24 + i * archW;
      final x2 = x1 + archW;
      final midX = (x1 + x2) / 2;
      // Top toran scallop
      final topArch = Path()
        ..moveTo(x1, 5)
        ..quadraticBezierTo(midX, 12, x2, 5);
      canvas.drawPath(topArch, toranPaint);

      // Bottom subtle matching scallop
      final botArch = Path()
        ..moveTo(x1, h - 5)
        ..quadraticBezierTo(midX, h - 11, x2, h - 5);
      canvas.drawPath(botArch, toranPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
