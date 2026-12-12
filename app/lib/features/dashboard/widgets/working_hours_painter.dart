part of '../../rider/rider_page.dart';

class _WorkingHoursPainter extends CustomPainter {
  _WorkingHoursPainter({this.fraction, this.hours, this.today = 0});
  final double? fraction;
  final List<double>? hours;
  final int today;
  @override
  void paint(Canvas canvas, Size size) {
    if (fraction != null) {
      final f = fraction!.clamp(0.0, 1.0);
      if (f > 0) {
        canvas.drawArc(
          Rect.fromCircle(center: const Offset(56, 56), radius: 50),
          -1.5707963267948966,
          6.283185307179586 * f,
          false,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 12
            ..strokeCap = StrokeCap.round,
        );
      }
      return;
    }
    final values = hours ?? [];
    for (var i = 0; i < values.length; i++) {
      final h = (values[i] / 10 * 88).clamp(0.0, 88.0); // 10h daily limit
      if (h <= 0) continue;
      final rect = Rect.fromLTWH(6 + i * 42, 88 - h, 26, h);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(h < 16 ? h / 2 : 8)),
        Paint()
          ..color = i == today
              ? const Color(0xFF6D2BD9)
              : const Color(0xFFB9A0EE),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WorkingHoursPainter old) {
    if (fraction != old.fraction ||
        today != old.today ||
        hours?.length != old.hours?.length) {
      return true;
    }
    for (var i = 0; i < (hours?.length ?? 0); i++) {
      if (hours![i] != old.hours![i]) return true;
    }
    return false;
  }
}


/// Dashboard button set into the rider's bottom bar: the bar's faint top
/// line rises in a soft curve around a round purple button, so the button
/// reads as part of the bar. Drawn at artwork size and scaled with the scene.
