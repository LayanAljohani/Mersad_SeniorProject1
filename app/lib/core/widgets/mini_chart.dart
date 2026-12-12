part of '../ui.dart';

class MiniChart extends StatelessWidget {
  const MiniChart({super.key, this.line = false, this.height = 190});
  final bool line;
  final double height;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: CustomPaint(painter: ChartPainter(line)),
  );
}

class ChartPainter extends CustomPainter {
  ChartPainter(this.line);
  final bool line;
  void label(
      Canvas c,
      String s,
      Offset o, {
        Color color = C.muted,
        double size = 11,
      }) {
    final p = TextPainter(
      text: TextSpan(
        text: s,
        style: tx(size, color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 120);
    p.paint(c, o);
  }

  @override
  void paint(Canvas c, Size s) {
    final left = 32.0,
        bottom = s.height - 35,
        w = s.width - left - 10,
        h = bottom - 20;
    final grid = Paint()
      ..color = C.pale
      ..strokeWidth = 1;
    for (int i = 0; i < 5; i++) {
      double y = bottom - h * i / 4;
      c.drawLine(Offset(left, y), Offset(s.width, y), grid);
      label(c, '${i * (line ? 10 : 20)}', Offset(2, y - 7));
    }
    if (line) {
      for (final data in [
        [13.0, 21, 26, 19, 27, 36, 27],
        [6.0, 10, 13, 9, 12, 19, 12],
      ]) {
        final color = data.first == 13 ? C.purple : C.orange;
        final p = Path();
        for (int i = 0; i < data.length; i++) {
          final x = left + w * i / 6, y = bottom - h * data[i] / 40;
          if (i == 0) {
            p.moveTo(x, y);
          } else {
            p.lineTo(x, y);
          }
        }
        final area = Path.from(p)
          ..lineTo(left + w, bottom)
          ..lineTo(left, bottom)
          ..close();
        c.drawPath(area, Paint()..color = color.withValues(alpha: .06));
        c.drawPath(
          p,
          Paint()
            ..color = color
            ..strokeWidth = 2
            ..style = PaintingStyle.stroke,
        );
        for (int i = 0; i < data.length; i++) {
          c.drawCircle(
            Offset(left + w * i / 6, bottom - h * data[i] / 40),
            4,
            Paint()..color = color,
          );
        }
      }
      for (int i = 0; i < 7; i++) {
        label(c, 'Oct ${i + 1}', Offset(left + w * i / 6 - 10, bottom + 10));
      }
    } else {
      const values = [65.0, 48, 42, 32];
      const names = ['Harsh braking', 'Acceleration', 'Speeding', 'Deviation'];
      const colors = [C.red, C.orange, C.purple, C.blue];
      for (int i = 0; i < 4; i++) {
        final x = left + w * (i + .15) / 4, bw = w * .17;
        final rh = h * values[i] / 80;
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, bottom - rh, bw, rh),
            const Radius.circular(4),
          ),
          Paint()..color = colors[i],
        );
        label(
          c,
          '${values[i].toInt()}',
          Offset(x + bw / 2 - 8, bottom - rh - 18),
          color: C.ink,
        );
        label(c, names[i], Offset(x - 5, bottom + 10), size: 10);
      }
    }
  }

  @override
  bool shouldRepaint(covariant ChartPainter old) => old.line != line;
}
