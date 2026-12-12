import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The green success check (Company Linked, Device Connected), animated:
/// the rings pop in, the tick draws itself, then one soft pulse spreads out.
class SuccessCheck extends StatefulWidget {
  const SuccessCheck({super.key, this.size = 128});

  final double size;

  @override
  State<SuccessCheck> createState() => _SuccessCheckState();
}

class _SuccessCheckState extends State<SuccessCheck>
    with SingleTickerProviderStateMixin {
  late final AnimationController controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..forward();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Respect "Reduce Motion": show the finished check straight away.
    if (MediaQuery.disableAnimationsOf(context)) controller.value = 1;
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: widget.size,
        child: AnimatedBuilder(
          animation: controller,
          builder: (context, _) => CustomPaint(
            painter: _CheckPainter(controller.value),
          ),
        ),
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  _CheckPainter(this.t);

  final double t;

  static const green = Color(0xFF15904D);

  double _part(double begin, double end, Curve curve) =>
      curve.transform(((t - begin) / (end - begin)).clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    // Artwork radii 64 / 48 / 38 on a 128 box.
    final unit = math.min(size.width, size.height) / 128;

    // One soft pulse after the tick is drawn.
    final pulse = _part(.62, 1, Curves.easeOut);
    if (pulse > 0 && pulse < 1) {
      canvas.drawCircle(
        c,
        unit * (38 + 30 * pulse),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = unit * 3
          ..color = green.withValues(alpha: .35 * (1 - pulse)),
      );
    }

    canvas.drawCircle(c, unit * 64 * _part(0, .45, Curves.elasticOut),
        Paint()..color = const Color(0xFFE3F4E9));
    canvas.drawCircle(c, unit * 48 * _part(.08, .5, Curves.elasticOut),
        Paint()..color = const Color(0xFFC9ECD7));
    canvas.drawCircle(c, unit * 38 * _part(.15, .5, Curves.easeOutBack),
        Paint()..color = green);

    // The tick (artwork: 180,191 → 191,202 → 212,179 around 195,190).
    final draw = _part(.42, .68, Curves.easeOutCubic);
    if (draw == 0) return;
    final tick = Path()
      ..moveTo(c.dx - 15 * unit, c.dy + 1 * unit)
      ..lineTo(c.dx - 4 * unit, c.dy + 12 * unit)
      ..lineTo(c.dx + 17 * unit, c.dy - 11 * unit);
    final metric = tick.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * draw),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7 * unit
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.t != t;
}

/// The confetti behind the check fades in and drifts outwards a little.
class SuccessConfetti extends StatefulWidget {
  const SuccessConfetti({
    super.key,
    required this.svg,
    required this.width,
    required this.height,
    required this.origin,
  });

  /// The artwork's Confetti layer, drawn on the full [width]×[height] page.
  final String svg;
  final double width, height;

  /// The check's centre, in page coordinates.
  final Offset origin;

  @override
  State<SuccessConfetti> createState() => _SuccessConfettiState();
}

class _SuccessConfettiState extends State<SuccessConfetti>
    with SingleTickerProviderStateMixin {
  late final AnimationController controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 450), () {
      if (mounted) controller.forward();
    });
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) controller.value = 1;
    final picture = SvgPicture.string(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${widget.width} '
      '${widget.height}">${widget.svg}</svg>',
      fit: BoxFit.fill,
      excludeFromSemantics: true,
    );
    final alignment = Alignment(
      widget.origin.dx / widget.width * 2 - 1,
      widget.origin.dy / widget.height * 2 - 1,
    );
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, child) {
          final v = Curves.easeOutBack.transform(controller.value);
          return Opacity(
            opacity: Curves.easeOut.transform(controller.value),
            child: Transform.scale(
              scale: .6 + .4 * v,
              alignment: alignment,
              child: child,
            ),
          );
        },
        child: picture,
      ),
    );
  }
}
