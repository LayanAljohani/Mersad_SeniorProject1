
import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

class SplashScreen extends StatefulWidget {
  final VoidCallback onFinished;

  const SplashScreen({
    super.key,
    required this.onFinished,
  });

  @override
  State<SplashScreen> createState() =>
      _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {

  late final AnimationController _controller;
  late final Animation<double> _logo;
  late final Animation<double> _rider;
  late final Animation<double> _route;
  late final Animation<double> _pin;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    );

    _logo = CurvedAnimation(
      parent: _controller,
      curve: const Interval(
        0.0, 0.40,
        curve: Curves.easeOutBack,
      ),
    );

    _rider = CurvedAnimation(
      parent: _controller,
      curve: const Interval(
        0.10, 0.75,
        curve: Curves.easeOutCubic,
      ),
    );

    _route = CurvedAnimation(
      parent: _controller,
      curve: const Interval(
        0.20, 0.85,
        curve: Curves.easeInOut,
      ),
    );

    _pin = CurvedAnimation(
      parent: _controller,
      curve: const Interval(
        0.70, 0.95,
        curve: Curves.elasticOut,
      ),
    );

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed &&
          mounted) {
        widget.onFinished();
      }
    });

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF241052),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;

          return AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              return Stack(
                clipBehavior: Clip.hardEdge,
                children: [

                  // Background
                  Positioned.fill(
                    child: SvgPicture.asset(
                      'assets/artwork/welcome-hero.svg',
                      fit: BoxFit.fill,
                    ),
                  ),

                  // Animated route
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _RoutePainter(_route.value),
                    ),
                  ),

                  // Logo and title
                  Positioned(
                    top: h * 0.25,
                    left: 0,
                    right: 0,
                    child: Opacity(
                      opacity: _logo.value
                          .clamp(0.0, 1.0)
                          .toDouble(),
                      child: Transform.scale(
                        scale: _logo.value,
                        child: Column(
                          children: [
                            Container(
                              width: w * 0.35,
                              height: w * 0.35,
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius:
                                BorderRadius.circular(28),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x667F45E8),
                                    blurRadius: 35,
                                  ),
                                ],
                              ),
                              child: Image.asset(
                                'assets/images/a356b75a279e69.png',
                                fit: BoxFit.contain,
                              ),
                            ),

                            const SizedBox(height: 18),

                            const Text(
                              'MERSAD',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 34,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.2,
                              ),
                            ),

                            const SizedBox(height: 8),

                            const Text(
                              'Rider Safety & Behavior Monitoring',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // Location pin
                  Positioned(
                    top: h * 0.37 - 36,
                    left: w * 0.84 - 20,
                    child: Transform.scale(
                      scale: _pin.value,
                      child: const Icon(
                        Icons.location_on,
                        color: Colors.white,
                        size: 40,
                        shadows: [
                          Shadow(
                            color: Color(0xFFBF91FF),
                            blurRadius: 20,
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Moving road
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    height: h * 0.11,
                    child: CustomPaint(
                      painter: _RoadPainter(
                        _controller.value,
                      ),
                    ),
                  ),

                  // Moving rider
                  Positioned(
                    bottom: h * 0.075,
                    left: -w + (w * 1.05 * _rider.value),
                    width: w * 0.90,
                    child: SvgPicture.asset(
                      'assets/artwork/welcome-rider.svg',
                      fit: BoxFit.contain,
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _RoutePainter extends CustomPainter {
  final double progress;

  _RoutePainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(-10, size.height * 0.73)
      ..cubicTo(
        size.width * 0.35,
        size.height * 0.82,
        size.width * 0.80,
        size.height * 0.60,
        size.width * 0.84,
        size.height * 0.37,
      );

    final metric = path.computeMetrics().first;

    final length = metric.length *
        progress.clamp(0.0, 1.0).toDouble();

    final glow = Paint()
      ..color = const Color(0xFFBF91FF)
      ..maskFilter =
      const MaskFilter.blur(BlurStyle.normal, 5);

    final dot = Paint()
      ..color = Colors.white;

    for (double d = 0; d < length; d += 10) {
      final point = metric.getTangentForOffset(d);

      if (point != null) {
        canvas.drawCircle(point.position, 4, glow);
        canvas.drawCircle(point.position, 1.7, dot);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RoutePainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}

class _RoadPainter extends CustomPainter {
  final double progress;

  _RoadPainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final road = Paint()
      ..color = const Color(0xFF160D32);

    canvas.drawRect(Offset.zero & size, road);

    final line = Paint()
      ..color = const Color(0xFF9265DB)
      ..strokeWidth = 2;

    canvas.drawLine(
      Offset.zero,
      Offset(size.width, 0),
      line,
    );

    final dash = Paint()
      ..color = Colors.white38
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    final shift = (progress * 300) % 48;

    for (double x = -48; x < size.width + 48; x += 48) {
      canvas.drawLine(
        Offset(x - shift, size.height * 0.55),
        Offset(x + 23 - shift, size.height * 0.55),
        dash,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RoadPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}
