import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/tokens.dart';
import 'orbit_palette.dart';

/// Card with an icon tile, title and optional trailing widget (switch, status pill…).
class SectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;
  final Widget? trailing;
  final Color? tint;
  const SectionCard({super.key, required this.title, required this.icon, required this.children, this.trailing, this.tint});
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(DaSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: (tint ?? context.oc.accent).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(DaRadius.sm),
                ),
                child: Icon(icon, size: 18, color: tint ?? context.oc.accent),
              ),
              const SizedBox(width: DaSpace.md),
              Expanded(
                child: Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: DaSpace.md),
          ...children,
        ],
      ),
    ),
  );
}

class KeyValue extends StatelessWidget {
  final String k, v;
  final Color? color;
  const KeyValue(this.k, this.v, {super.key, this.color});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(k, style: TextStyle(color: context.oc.text2)),
        ),
        const SizedBox(width: DaSpace.md),
        Flexible(
          flex: 2,
          child: Text(
            v,
            textAlign: TextAlign.right,
            style: TextStyle(color: color, fontWeight: FontWeight.w500, fontFeatures: DaFonts.tabular),
          ),
        ),
      ],
    ),
  );
}
