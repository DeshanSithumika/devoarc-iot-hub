import 'package:material_ui/material_ui.dart';

/// DevoArc design tokens. Dark navy is the primary experience; teal is the single accent.
abstract final class DaColors {
  // Dark surfaces, from deepest to most raised.
  static const navy975 = Color(0xFF050B16);
  static const navy950 = Color(0xFF070F1C);
  static const navy900 = Color(0xFF0B1730);
  static const navy850 = Color(0xFF0F1D36);
  static const navy800 = Color(0xFF142541);
  static const navy750 = Color(0xFF1A2E4F);
  static const navy700 = Color(0xFF22385E);
  static const navy600 = Color(0xFF2E4670);

  static const teal = Color(0xFF1CC6B4);
  static const tealBright = Color(0xFF3FE0CD);
  static const tealDeep = Color(0xFF0E9C8E);
  static const tealSoft = Color(0xFF0F3B42);
  static const white = Color(0xFFF4F7FA);
  static const grey300 = Color(0xFFC3CCD8);
  static const grey400 = Color(0xFF9AA7B8);
  static const grey500 = Color(0xFF6B7A8D);
  static const grey100 = Color(0xFFEEF1F5);
  static const grey50 = Color(0xFFF6F8FA);

  // Status
  static const ok = Color(0xFF3FC98A);
  static const warn = Color(0xFFE8AA43);
  static const error = Color(0xFFE35D5D);
  static const info = Color(0xFF5AA9F0);

  /// Parses "#RRGGBB" (manifest accent colours). Returns null for anything else.
  static Color? tryParseHex(String? hex) {
    if (hex == null) return null;
    final m = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(hex.trim());
    if (m == null) return null;
    return Color(0xFF000000 | int.parse(m[1]!, radix: 16));
  }
}

/// 8-point spacing scale.
abstract final class DaSpace {
  static const xs = 4.0, sm = 8.0, md = 12.0, lg = 16.0, xl = 24.0, xxl = 32.0, xxxl = 48.0;
  static const gutter = 16.0;

  /// Content is centred and capped at this width on tablets.
  static const maxContentWidth = 720.0;
}

abstract final class DaRadius {
  static const xs = 6.0, sm = 10.0, md = 14.0, lg = 20.0, xl = 28.0, pill = 999.0;
}

abstract final class DaMotion {
  static const fast = Duration(milliseconds: 150);
  static const normal = Duration(milliseconds: 250);
  static const slow = Duration(milliseconds: 300);
  static const stagger = Duration(milliseconds: 40);
  static const curve = Curves.easeOutCubic;
  static const emphasized = Curves.easeOutQuart;

  /// Honours the OS "reduce motion" setting.
  static bool reduced(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}

/// Minimum touch target (Material accessibility guidance).
const double kMinTouchTarget = 48;

/// Bundled type families: Space Grotesk for display/headlines (technical, aerospace feel),
/// Inter for everything else (legibility at small sizes, tabular figures for telemetry).
abstract final class DaFonts {
  static const display = 'SpaceGrotesk';
  static const body = 'Inter';
  static const tabular = [FontFeature.tabularFigures()];
}
