import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';
import '../../features/modules/data/module_icon_loader.dart';
import '../../features/modules/domain/module_manifest.dart';
import 'da_widgets.dart';

/// A module's icon. Shows the publisher's icon from the catalogue when the manifest carries both
/// `iconUrl` and `iconSha256` (the loader only returns bytes whose hash matches the signed
/// manifest); otherwise, or while loading / on failure, the built-in [fallback] glyph tinted with
/// the manifest's accent colour.
class ModuleIcon extends ConsumerWidget {
  const ModuleIcon({super.key, required this.manifest, required this.fallback, this.size = 44, this.heroTag});

  final ModuleManifest? manifest;
  final IconData fallback;
  final double size;

  /// When set, wraps the icon in a Hero for list → detail transitions.
  final Object? heroTag;

  /// Accent colour declared by the manifest, if valid.
  static Color? accentOf(ModuleManifest? m) => DaColors.tryParseHex(m?.accentColor);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = manifest;
    final accent = accentOf(m);
    final url = m?.iconUrl, sha = m?.iconSha256;
    Widget glyph = ModuleGlyph(fallback, size: size, color: accent);
    if (url != null && sha != null) {
      final bytes = ref.watch(moduleIconProvider((url, sha))).value;
      if (bytes != null) {
        glyph = ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.3),
          child: Image.memory(
            bytes,
            width: size,
            height: size,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => ModuleGlyph(fallback, size: size, color: accent),
          ),
        );
      }
    }
    final labelled = Semantics(
      label: m == null ? null : '${m.name} icon',
      image: true,
      child: SizedBox(
        width: size,
        height: size,
        child: AnimatedSwitcher(
          duration: DaMotion.reduced(context) ? Duration.zero : DaMotion.normal,
          child: KeyedSubtree(key: ValueKey(glyph.runtimeType), child: glyph),
        ),
      ),
    );
    if (heroTag == null) return labelled;
    return Hero(
      tag: heroTag!,
      child: Material(type: MaterialType.transparency, child: labelled),
    );
  }
}
