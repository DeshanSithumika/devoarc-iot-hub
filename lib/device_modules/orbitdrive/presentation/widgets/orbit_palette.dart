import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../app/theme/tokens.dart';

/// Maps the stand-alone app's colour roles onto the hub design system (colour scheme + status colours),
/// so the OrbitDrive screens follow the hub theme in dark and light mode.
class OrbitPalette {
  OrbitPalette(BuildContext context) : _cs = Theme.of(context).colorScheme, _st = Theme.of(context).extension<DaStatusColors>();
  final ColorScheme _cs;
  final DaStatusColors? _st;

  Color get accent => _cs.primary;
  Color get accentSoft => _cs.primaryContainer;
  Color get text => _cs.onSurface;
  Color get text2 => _cs.onSurfaceVariant;
  Color get bg => _cs.surface;
  Color get bg2 => _cs.surfaceContainerLow;
  Color get bg3 => _cs.surfaceContainerHigh;
  Color get line => _cs.outlineVariant;
  Color get ok => _st?.ok ?? DaColors.ok;
  Color get warn => _st?.warn ?? DaColors.warn;
  Color get err => _st?.error ?? DaColors.error;
}

extension OrbitPaletteX on BuildContext {
  OrbitPalette get oc => OrbitPalette(this);
}

/// Round OrbitDrive badge (stands in for the product logo image).
class OrbitBadge extends StatelessWidget {
  const OrbitBadge({super.key, this.size = 64});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: context.oc.accentSoft,
      border: Border.all(color: context.oc.accent, width: 2),
    ),
    child: Icon(Icons.trip_origin, size: size * 0.55, color: context.oc.accent, semanticLabel: 'OrbitDrive'),
  );
}
