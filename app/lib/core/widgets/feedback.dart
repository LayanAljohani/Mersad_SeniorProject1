part of '../ui.dart';

void toast(BuildContext context, String text) =>
    mui.ScaffoldMessenger.of(context).showSnackBar(
      mui.SnackBar(
        content: Text(text),
        behavior: mui.SnackBarBehavior.floating,
      ),
    );

class CompanyAvatar extends StatelessWidget {
  const CompanyAvatar(this.name, {super.key, this.size = 38});
  final String name;
  final double size;
  Color get color => name == 'Jahez'
      ? C.red
      : name == 'Keeta'
      ? const Color(0xFFFFB900)
      : const Color(0xFFFFCB3D);
  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: size / 2,
    backgroundColor: color,
    child: Text(
      name.substring(0, 1),
      style: tx(
        size * .43,
        weight: FontWeight.w700,
        color: name == 'Jahez' ? Colors.white : C.ink,
      ),
    ),
  );
}

class DemoNote extends StatelessWidget {
  const DemoNote({super.key});
  @override
  Widget build(BuildContext context) => const Tooltip(
    message: 'Figma design preview with example content. Sign in to use the live database workspace.',
    child: Badge('Demo workspace'),
  );
}

