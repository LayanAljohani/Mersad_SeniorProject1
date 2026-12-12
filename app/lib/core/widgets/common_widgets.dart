part of '../ui.dart';

class Brand extends StatelessWidget {
  const Brand({
    super.key,
    this.size = 24,
    this.light = false,
    this.stacked = false,
    this.rider = false,
    this.markWidth,
    this.markHeight,
  });
  final double size;
  final bool light, stacked, rider;
  final double? markWidth, markHeight;
  @override
  Widget build(BuildContext context) {
    final parts = <Widget>[
      Image.asset(
        light ? 'assets/images/1b94ce48ec71ba.png' : logoAsset,
        width: markWidth ?? size * 1.8,
        height: markHeight ?? size * 1.15,
        fit: BoxFit.contain,
        semanticLabel: 'MERSAD logo',
      ),
      SizedBox(width: stacked ? 0 : 10, height: stacked ? 14 : 0),
      Text(
        'MERSAD',
        style: (rider ? txRider : tx)(
          size,
          weight: FontWeight.w800,
          color: light ? Colors.white : C.ink,
        ),
      ),
    ];
    return stacked
        ? Column(mainAxisSize: MainAxisSize.min, children: parts)
        : Row(mainAxisSize: MainAxisSize.min, children: parts);
  }
}

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = 20,
    this.color = Colors.white,
    this.border = false,
  });
  final Widget child;
  final double padding;
  final Color color;
  final bool border;
  @override
  Widget build(BuildContext context) => Material(
    color: color,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: border ? const BorderSide(color: C.border) : BorderSide.none,
    ),
    child: Padding(padding: EdgeInsets.all(padding), child: child),
  );
}

class Badge extends StatelessWidget {
  const Badge(this.label, {super.key, this.color = C.purple});
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .10),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      label,
      style: tx(11, weight: FontWeight.w700, color: color),
    ),
  );
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton(
      this.label, {
        super.key,
        required this.onPressed,
        this.icon,
        this.outlined = false,
        this.rider = false,
        this.height,
        this.radius,
      });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool outlined, rider;
  final double? height, radius;
  @override
  Widget build(BuildContext context) {
    final child = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 8)],
        Flexible(child: Text(label, textAlign: TextAlign.center)),
      ],
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius ?? (rider ? 18 : 14)),
    );
    final text = (rider ? txRider : tx)(
      rider ? 16.5 : 15.5,
      weight: FontWeight.w700,
      color: outlined ? C.purple : Colors.white,
    );
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: height ?? (rider ? 56 : 52)),
      child: outlined
          ? OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          shape: shape,
          side: BorderSide(color: C.purple, width: rider ? 1.8 : 1),
          textStyle: text,
          padding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 14,
          ),
        ),
        child: DefaultTextStyle(style: text, child: child),
      )
          : FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          shape: shape,
          textStyle: text,
          padding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 14,
          ),
        ),
        child: DefaultTextStyle(style: text, child: child),
      ),
    );
  }
}


