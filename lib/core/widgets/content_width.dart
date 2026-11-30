import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';

/// Centres content and caps its width so layouts stay readable on tablets.
class ContentWidth extends StatelessWidget {
  const ContentWidth({super.key, required this.child, this.maxWidth = DaSpace.maxContentWidth});
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

/// Horizontal padding that keeps sliver content within [DaSpace.maxContentWidth] on wide screens
/// while keeping the 16px gutter on phones. Use with SliverPadding / ListView padding.
EdgeInsets contentInsets(BuildContext context, {double top = 0, double bottom = 0}) {
  final w = MediaQuery.sizeOf(context).width;
  final side = w > DaSpace.maxContentWidth + 2 * DaSpace.gutter ? (w - DaSpace.maxContentWidth) / 2 : DaSpace.gutter;
  return EdgeInsets.fromLTRB(side, top, side, bottom);
}
