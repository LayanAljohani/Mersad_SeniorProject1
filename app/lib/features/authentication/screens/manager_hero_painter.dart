part of '../auth_page.dart';

// Native decoration follows the route geometry in the exported manager hero.
class _HeroRoutes extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final scale = Offset(size.width / 700, size.height / 820);
    Offset p(double x, double y) => Offset(x * scale.dx, y * scale.dy);
    final paint = Paint()
      ..color = const Color(0xFF15904D).withValues(alpha: .7)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    final paths = [
      Path()
        ..moveTo(p(285, 0).dx, p(285, 0).dy)
        ..lineTo(p(410, 385).dx, p(410, 385).dy)
        ..lineTo(p(635, 765).dx, p(635, 765).dy),
      Path()
        ..moveTo(p(0, 345).dx, p(0, 345).dy)
        ..lineTo(p(123, 295).dx, p(123, 295).dy)
        ..lineTo(p(383, 340).dx, p(383, 340).dy),
      Path()
        ..moveTo(p(0, 638).dx, p(0, 638).dy)
        ..lineTo(p(410, 385).dx, p(410, 385).dy)
        ..lineTo(p(615, 336).dx, p(615, 336).dy)
        ..lineTo(p(700, 360).dx, p(700, 360).dy),
      Path()
        ..moveTo(p(357, 190).dx, p(357, 190).dy)
        ..lineTo(p(700, 152).dx, p(700, 152).dy),
    ];
    for (final path in paths) {
      canvas.drawPath(
        path,
        Paint()
          ..color = Colors.white
          ..strokeWidth = 7
          ..style = PaintingStyle.stroke,
      );
      canvas.drawPath(path, paint);
    }
    for (final marker in [p(46, 326), p(411, 183), p(509, 540), p(57, 604)]) {
      canvas.save();
      canvas.translate(marker.dx, marker.dy);
      canvas.rotate(-.5);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-25, -10, 50, 20),
          const Radius.circular(10),
        ),
        Paint()..color = C.purple,
      );
      canvas.drawCircle(const Offset(4, 0), 8, Paint()..color = Colors.white);
      canvas.drawLine(
        const Offset(14, -16),
        const Offset(14, 16),
        Paint()
          ..color = C.ink
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
