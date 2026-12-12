part of '../../rider/rider_page.dart';

class DashboardDock extends StatefulWidget {
  const DashboardDock({super.key, required this.onTap});
  final VoidCallback onTap;

  // Geometry in 390-wide artwork points.
  static const double radius = 30; // curve around the button
  static const double shoulder = 20; // how far the curve eases into the bar
  static const double drop = 10; // curve/button centre sits this far below the bar's top
  static const double button = 46;
  static const double width = 2 * (radius + shoulder) + 8;
  static const double above = radius - drop + 4; // dock height above the bar's top
  // Reaches below the bar's top so the whole button is inside the tap area.
  static const double below = drop + button / 2 + 4;
  static const double height = above + below;

  @override
  State<DashboardDock> createState() => _DashboardDockState();
}

class _DashboardDockState extends State<DashboardDock>
    with SingleTickerProviderStateMixin {
  late final AnimationController glow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      glow.value = .5;
      glow.stop();
    } else if (!glow.isAnimating) {
      glow.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FittedBox(
    child: SizedBox(
      width: DashboardDock.width,
      height: DashboardDock.height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          const Positioned.fill(
              child: IgnorePointer(child: CustomPaint(painter: _DockCurve()))),
          Positioned(
            left: (DashboardDock.width - DashboardDock.button) / 2,
            top: DashboardDock.above + DashboardDock.drop - DashboardDock.button / 2,
            width: DashboardDock.button,
            height: DashboardDock.button,
            child: Semantics(
              button: true,
              label: 'Dashboard',
              child: AnimatedBuilder(
                animation: glow,
                builder: (context, child) {
                  final t = Curves.easeInOut.transform(glow.value);
                  return DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF6D28D9)
                              .withValues(alpha: .14 + .14 * t),
                          blurRadius: 16 + 8 * t,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: child,
                  );
                },
                child: Material(
                  shape: CircleBorder(
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: .35),
                      width: 1,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Ink(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment(-.8, -1),
                        end: Alignment(.8, 1),
                        colors: [Color(0xFF9F7AEA), Color(0xFF6D28D9), Color(0xFF4C1D95)],
                        stops: [0, .55, 1],
                      ),
                    ),
                    child: InkWell(
                      onTap: widget.onTap,
                      excludeFromSemantics: true,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          // Soft glassy shine across the top.
                          Positioned(
                            top: 2,
                            left: 8,
                            right: 8,
                            height: 20,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(20),
                                  bottom: Radius.circular(12),
                                ),
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.white.withValues(alpha: .30),
                                    Colors.white.withValues(alpha: 0),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.grid_view_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// White bump continuing the bottom bar, outlined by the bar's faint top line.
class _DockCurve extends CustomPainter {
  const _DockCurve();

  @override
  void paint(Canvas canvas, Size size) {
    const r = DashboardDock.radius, s = DashboardDock.shoulder;
    final cx = size.width / 2;
    const top = DashboardDock.above; // the bar's top edge
    const cy = top + DashboardDock.drop; // curve centre, below the edge
    const a = 38 * math.pi / 180; // where the shoulders meet the arc
    final left = Offset(cx - r * math.cos(a), cy - r * math.sin(a));
    final right = Offset(cx + r * math.cos(a), cy - r * math.sin(a));
    final edge = ui.Path()
      ..moveTo(0, top)
      ..lineTo(cx - r - s, top)
      ..cubicTo(cx - r - s / 3, top, cx - r - 1, left.dy + 3, left.dx, left.dy)
      ..arcTo(
        Rect.fromCircle(center: Offset(cx, cy), radius: r),
        math.pi + a,
        math.pi - 2 * a,
        false,
      )
      ..cubicTo(cx + r + 1, right.dy + 3, cx + r + s / 3, top, cx + r + s, top)
      ..lineTo(size.width, top);
    // Only cover the bar's own top line; leave the Trips/Device icons alone.
    final fill = ui.Path.from(edge)
      ..lineTo(size.width, top + 3)
      ..lineTo(0, top + 3)
      ..close();
    canvas
      ..drawPath(fill, Paint()..color = Colors.white)
      ..drawPath(
        edge,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = const Color(0xFFE2D9F6),
      );
  }

  @override
  bool shouldRepaint(_DockCurve oldDelegate) => false;
}
