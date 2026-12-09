import 'module_manifest.dart';

/// Minimal semantic version (major.minor.patch; pre-release suffixes are ignored).
class SemVer implements Comparable<SemVer> {
  const SemVer(this.major, this.minor, this.patch);

  static SemVer? tryParse(String v) {
    final m = RegExp(r'^(\d+)\.(\d+)\.(\d+)').firstMatch(v.trim());
    if (m == null) return null;
    return SemVer(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  }

  final int major, minor, patch;

  @override
  int compareTo(SemVer o) => major != o.major
      ? major.compareTo(o.major)
      : minor != o.minor
      ? minor.compareTo(o.minor)
      : patch.compareTo(o.patch);

  bool operator <(SemVer o) => compareTo(o) < 0;
  bool operator >(SemVer o) => compareTo(o) > 0;

  @override
  String toString() => '$major.$minor.$patch';
}

class CompatibilityResult {
  const CompatibilityResult.ok() : compatible = true, reason = null;
  const CompatibilityResult.no(this.reason) : compatible = false;
  final bool compatible;
  final String? reason;
}

/// Decides whether a manifest can be activated on this app build and platform.
abstract final class Compatibility {
  static CompatibilityResult check(
    ModuleManifest m, {
    required String coreVersion,
    required String platform,
    required bool hasImplementation,
    String? implementationProblem,
  }) {
    final core = SemVer.tryParse(coreVersion);
    final min = SemVer.tryParse(m.minimumCoreVersion);
    if (core == null || min == null) return const CompatibilityResult.no('Invalid version information');
    if (core < min) {
      return CompatibilityResult.no('Requires DevoArc IoT Hub ${m.minimumCoreVersion} or newer. Update the app.');
    }
    if (!m.supportedPlatforms.contains(platform)) {
      return CompatibilityResult.no('Not available on $platform');
    }
    if (!hasImplementation) {
      // Neither built-in code nor a usable declarative definition.
      return CompatibilityResult.no(implementationProblem ?? 'This module needs a newer version of the app.');
    }
    return const CompatibilityResult.ok();
  }

  /// True when [available] is newer than [installed].
  static bool isUpdate(String installed, String available) {
    final a = SemVer.tryParse(installed), b = SemVer.tryParse(available);
    return a != null && b != null && b > a;
  }
}
