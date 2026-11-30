import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Semantic status colours that both themes provide.
@immutable
class DaStatusColors extends ThemeExtension<DaStatusColors> {
  const DaStatusColors({required this.ok, required this.warn, required this.error, required this.info, required this.muted});

  final Color ok, warn, error, info, muted;

  @override
  DaStatusColors copyWith({Color? ok, Color? warn, Color? error, Color? info, Color? muted}) => DaStatusColors(
    ok: ok ?? this.ok,
    warn: warn ?? this.warn,
    error: error ?? this.error,
    info: info ?? this.info,
    muted: muted ?? this.muted,
  );

  @override
  DaStatusColors lerp(ThemeExtension<DaStatusColors>? other, double t) {
    if (other is! DaStatusColors) return this;
    return DaStatusColors(
      ok: Color.lerp(ok, other.ok, t)!,
      warn: Color.lerp(warn, other.warn, t)!,
      error: Color.lerp(error, other.error, t)!,
      info: Color.lerp(info, other.info, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
    );
  }
}

/// Brand surfaces that Material roles do not cover (hero gradients, hairlines).
@immutable
class DaSurfaces extends ThemeExtension<DaSurfaces> {
  const DaSurfaces({required this.heroTop, required this.heroBottom, required this.hairline, required this.glow});

  final Color heroTop, heroBottom, hairline, glow;

  @override
  DaSurfaces copyWith({Color? heroTop, Color? heroBottom, Color? hairline, Color? glow}) => DaSurfaces(
    heroTop: heroTop ?? this.heroTop,
    heroBottom: heroBottom ?? this.heroBottom,
    hairline: hairline ?? this.hairline,
    glow: glow ?? this.glow,
  );

  @override
  DaSurfaces lerp(ThemeExtension<DaSurfaces>? other, double t) {
    if (other is! DaSurfaces) return this;
    return DaSurfaces(
      heroTop: Color.lerp(heroTop, other.heroTop, t)!,
      heroBottom: Color.lerp(heroBottom, other.heroBottom, t)!,
      hairline: Color.lerp(hairline, other.hairline, t)!,
      glow: Color.lerp(glow, other.glow, t)!,
    );
  }
}

extension DaThemeX on BuildContext {
  DaStatusColors get status => Theme.of(this).extension<DaStatusColors>()!;
  DaSurfaces get surfaces => Theme.of(this).extension<DaSurfaces>()!;
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}

abstract final class AppTheme {
  static ThemeData dark() => _build(
    const ColorScheme.dark(
      primary: DaColors.teal,
      onPrimary: DaColors.navy975,
      primaryContainer: DaColors.tealSoft,
      onPrimaryContainer: DaColors.tealBright,
      secondary: DaColors.grey300,
      onSecondary: DaColors.navy950,
      secondaryContainer: DaColors.navy750,
      onSecondaryContainer: DaColors.white,
      surface: DaColors.navy950,
      onSurface: DaColors.white,
      onSurfaceVariant: DaColors.grey400,
      surfaceContainerLowest: DaColors.navy975,
      surfaceContainerLow: DaColors.navy900,
      surfaceContainer: DaColors.navy850,
      surfaceContainerHigh: DaColors.navy800,
      surfaceContainerHighest: DaColors.navy750,
      outline: DaColors.navy600,
      outlineVariant: DaColors.navy800,
      error: DaColors.error,
      inverseSurface: DaColors.white,
      onInverseSurface: DaColors.navy900,
    ),
    const DaStatusColors(ok: DaColors.ok, warn: DaColors.warn, error: DaColors.error, info: DaColors.info, muted: DaColors.grey400),
    const DaSurfaces(heroTop: Color(0xFF12284A), heroBottom: DaColors.navy950, hairline: Color(0xFF1B2D4D), glow: Color(0xFF0E4F55)),
    scaffold: DaColors.navy950,
  );

  static ThemeData light() => _build(
    const ColorScheme.light(
      primary: Color(0xFF0B8A7E),
      onPrimary: Colors.white,
      primaryContainer: Color(0xFFD3F3EE),
      onPrimaryContainer: Color(0xFF064E47),
      secondary: DaColors.navy800,
      onSecondary: Colors.white,
      secondaryContainer: Color(0xFFE3E9F2),
      onSecondaryContainer: DaColors.navy900,
      surface: DaColors.grey50,
      onSurface: DaColors.navy900,
      onSurfaceVariant: Color(0xFF4F5F74),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: Colors.white,
      surfaceContainer: Color(0xFFF1F4F8),
      surfaceContainerHigh: Color(0xFFEAEEF3),
      surfaceContainerHighest: Color(0xFFE1E7EE),
      outline: Color(0xFFC9D2DD),
      outlineVariant: Color(0xFFE3E8EE),
      error: Color(0xFFC63D3D),
      inverseSurface: DaColors.navy900,
      onInverseSurface: DaColors.white,
    ),
    const DaStatusColors(
      ok: Color(0xFF16875A),
      warn: Color(0xFFA3650F),
      error: Color(0xFFC63D3D),
      info: Color(0xFF2669AD),
      muted: Color(0xFF5E6D80),
    ),
    const DaSurfaces(heroTop: Color(0xFFDDF1EF), heroBottom: DaColors.grey50, hairline: Color(0xFFE3E8EE), glow: Color(0xFFB9E8E1)),
    scaffold: DaColors.grey50,
  );

  static TextTheme _type(TextTheme t, ColorScheme c) {
    TextStyle? d(TextStyle? s, double size, FontWeight w, double ls, {double h = 1.15}) =>
        s?.copyWith(fontFamily: DaFonts.display, fontSize: size, fontWeight: w, letterSpacing: ls, height: h, color: c.onSurface);
    TextStyle? b(TextStyle? s, double size, FontWeight w, {double ls = 0, double h = 1.4, Color? color}) =>
        s?.copyWith(fontFamily: DaFonts.body, fontSize: size, fontWeight: w, letterSpacing: ls, height: h, color: color ?? c.onSurface);
    return t.copyWith(
      displayLarge: d(t.displayLarge, 52, FontWeight.w700, -1.6, h: 1.05),
      displayMedium: d(t.displayMedium, 42, FontWeight.w700, -1.2, h: 1.05),
      displaySmall: d(t.displaySmall, 34, FontWeight.w700, -0.9, h: 1.1),
      headlineLarge: d(t.headlineLarge, 30, FontWeight.w700, -0.7),
      headlineMedium: d(t.headlineMedium, 26, FontWeight.w700, -0.5),
      headlineSmall: d(t.headlineSmall, 22, FontWeight.w600, -0.3),
      titleLarge: d(t.titleLarge, 20, FontWeight.w600, -0.2, h: 1.25),
      titleMedium: b(t.titleMedium, 16, FontWeight.w600, ls: -0.1, h: 1.3),
      titleSmall: b(t.titleSmall, 14, FontWeight.w600, h: 1.3),
      bodyLarge: b(t.bodyLarge, 16, FontWeight.w400, h: 1.5),
      bodyMedium: b(t.bodyMedium, 14, FontWeight.w400, h: 1.45),
      bodySmall: b(t.bodySmall, 12.5, FontWeight.w400, h: 1.4, color: c.onSurfaceVariant),
      labelLarge: b(t.labelLarge, 14, FontWeight.w600, ls: 0.1, h: 1.2),
      labelMedium: b(t.labelMedium, 12, FontWeight.w600, ls: 0.2, h: 1.2),
      labelSmall: b(t.labelSmall, 11, FontWeight.w700, ls: 1.2, h: 1.2, color: c.onSurfaceVariant),
    );
  }

  static ThemeData _build(ColorScheme scheme, DaStatusColors status, DaSurfaces surfaces, {required Color scaffold}) {
    final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: scheme.brightness, fontFamily: DaFonts.body);
    final t = _type(base.textTheme, scheme);
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(DaRadius.md));
    final dark = scheme.brightness == Brightness.dark;
    return base.copyWith(
      scaffoldBackgroundColor: scaffold,
      canvasColor: scaffold,
      extensions: [status, surfaces],
      textTheme: t,
      splashFactory: InkSparkle.splashFactory,
      pageTransitionsTheme: const PageTransitionsTheme(
        // iOS keeps the native Cupertino swipe-back transition (framework default when unset).
        builders: {TargetPlatform.android: FadeForwardsPageTransitionsBuilder()},
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scaffold,
        surfaceTintColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        // Explicit so transparent app bars over hero headers keep legible status-bar icons.
        systemOverlayStyle: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        titleSpacing: DaSpace.gutter,
        titleTextStyle: t.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DaRadius.lg),
          side: BorderSide(color: surfaces.hairline),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: dark ? DaColors.navy975 : Colors.white,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
        indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(DaRadius.md)),
        height: 70,
        elevation: 0,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(size: 24, color: s.contains(WidgetState.selected) ? scheme.onPrimaryContainer : scheme.onSurfaceVariant),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => t.labelMedium!.copyWith(
            color: s.contains(WidgetState.selected) ? scheme.onSurface : scheme.onSurfaceVariant,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: shape,
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: DaSpace.xl),
          textStyle: t.labelLarge!.copyWith(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: shape,
          minimumSize: const Size(64, 52),
          foregroundColor: scheme.onSurface,
          side: BorderSide(color: scheme.outline),
          textStyle: t.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(minimumSize: const Size(48, kMinTouchTarget), textStyle: t.labelLarge),
      ),
      iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(minimumSize: const Size(kMinTouchTarget, kMinTouchTarget))),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 2,
        highlightElevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(DaRadius.lg)),
        extendedTextStyle: t.labelLarge!.copyWith(fontWeight: FontWeight.w700),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainer,
        hintStyle: t.bodyMedium!.copyWith(color: scheme.onSurfaceVariant),
        prefixIconColor: scheme.onSurfaceVariant,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DaRadius.md),
          borderSide: BorderSide(color: surfaces.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DaRadius.md),
          borderSide: BorderSide(color: surfaces.hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DaRadius.md),
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: scheme.surfaceContainerLow,
        selectedColor: scheme.primaryContainer,
        labelStyle: t.labelMedium,
        secondaryLabelStyle: t.labelMedium!.copyWith(color: scheme.onPrimaryContainer),
        padding: const EdgeInsets.symmetric(horizontal: DaSpace.sm, vertical: 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(DaRadius.pill)),
        side: BorderSide(color: surfaces.hairline),
        showCheckmark: false,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: scheme.outline,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(DaRadius.xl))),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: t.titleLarge,
        contentTextStyle: t.bodyMedium!.copyWith(color: scheme.onSurfaceVariant),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(DaRadius.xl)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        textStyle: t.bodyMedium,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(DaRadius.md)),
      ),
      listTileTheme: ListTileThemeData(
        minVerticalPadding: 12,
        contentPadding: const EdgeInsets.symmetric(horizontal: DaSpace.lg),
        iconColor: scheme.onSurfaceVariant,
        titleTextStyle: t.bodyLarge!.copyWith(fontWeight: FontWeight.w500),
        subtitleTextStyle: t.bodySmall,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: t.bodyMedium!.copyWith(color: scheme.onInverseSurface),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(DaRadius.md)),
        insetPadding: const EdgeInsets.fromLTRB(DaSpace.gutter, 0, DaSpace.gutter, DaSpace.lg),
      ),
      dividerTheme: DividerThemeData(color: surfaces.hairline, thickness: 1, space: 1),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary, linearTrackColor: scheme.surfaceContainerHigh),
      badgeTheme: BadgeThemeData(backgroundColor: scheme.primary, textColor: scheme.onPrimary),
      switchTheme: SwitchThemeData(
        trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.transparent : scheme.outline),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          minimumSize: WidgetStateProperty.all(const Size(0, kMinTouchTarget)),
          shape: WidgetStateProperty.all(RoundedRectangleBorder(borderRadius: BorderRadius.circular(DaRadius.md))),
          side: WidgetStateProperty.all(BorderSide(color: scheme.outline)),
          textStyle: WidgetStateProperty.all(t.labelLarge),
        ),
      ),
    );
  }
}
