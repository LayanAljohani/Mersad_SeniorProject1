part of '../ui.dart';

class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    required this.subtitle,
    required this.icon,
    this.color = C.purple,
    this.trend,
  });
  final String label, value, subtitle;
  final IconData icon;
  final Color color;
  final String? trend;
  @override
  Widget build(BuildContext context) => Panel(
    padding: 18,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: color.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: color, size: 25),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: tx(13, weight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(value, style: tx(34, weight: FontWeight.w800)),
              Text(subtitle, style: tx(11, color: C.muted)),
            ],
          ),
        ),
        if (trend != null)
          Text(
            trend!,
            style: tx(12, color: C.green, weight: FontWeight.w700),
          ),
      ],
    ),
  );
}

