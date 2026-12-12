part of '../../ui.dart';

class MapPreview extends StatefulWidget {
  const MapPreview({
    super.key,
    this.height = 230,
    this.asset = mapAsset,
    this.onEvent,
    this.route = false,
  });
  final double height;
  final String asset;
  final VoidCallback? onEvent;
  final bool route;
  @override
  State<MapPreview> createState() => _MapPreviewState();
}

class _MapPreviewState extends State<MapPreview> {
  final TransformationController controller = TransformationController();
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void zoom(double amount) {
    setState(
          () =>
      controller.value = controller.value.clone()
        ..scaleByDouble(amount, amount, 1, 1),
    );
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: SizedBox(
      height: widget.height,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          InteractiveViewer(
            transformationController: controller,
            minScale: 1,
            maxScale: 4,
            child: Image.asset(
              widget.asset,
              fit: BoxFit.cover,
              semanticLabel: 'Jeddah demonstration map from the Figma design',
            ),
          ),
          if (widget.route)
            IgnorePointer(child: CustomPaint(painter: RoutePainter())),
          Positioned(
            left: 12,
            bottom: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .95),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text('Demo map', style: tx(10, color: C.muted)),
            ),
          ),
          Positioned(
            right: 10,
            top: 10,
            child: Panel(
              padding: 0,
              child: Column(
                children: [
                  IconButton(
                    tooltip: 'Zoom in',
                    onPressed: () => zoom(1.25),
                    icon: const Icon(Icons.add),
                  ),
                  IconButton(
                    tooltip: 'Zoom out',
                    onPressed: () => zoom(.8),
                    icon: const Icon(Icons.remove),
                  ),
                  IconButton(
                    tooltip: 'Reset map view',
                    onPressed: () =>
                        setState(() => controller.value = Matrix4.identity()),
                    icon: const Icon(Icons.my_location_outlined),
                  ),
                ],
              ),
            ),
          ),
          if (widget.onEvent != null)
            Positioned(
              left: widget.asset == mapAsset ? 250 : 100,
              top: 70,
              child: IconButton.filled(
                tooltip: 'View demo event',
                onPressed: widget.onEvent,
                style: IconButton.styleFrom(backgroundColor: C.red),
                icon: const Icon(
                  Icons.priority_high,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class RoutePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Path()
      ..moveTo(size.width * .18, size.height * .72)
      ..lineTo(size.width * .32, size.height * .56)
      ..lineTo(size.width * .53, size.height * .65)
      ..lineTo(size.width * .68, size.height * .34)
      ..lineTo(size.width * .85, size.height * .23);
    canvas.drawPath(
      p,
      Paint()
        ..color = C.purple
        ..strokeWidth = 5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
    for (final o in [
      Offset(size.width * .18, size.height * .72),
      Offset(size.width * .85, size.height * .23),
    ]) {
      canvas.drawCircle(o, 9, Paint()..color = Colors.white);
      canvas.drawCircle(o, 5, Paint()..color = C.purple);
    }
  }

  @override
  bool shouldRepaint(covariant RoutePainter oldDelegate) => false;
}

