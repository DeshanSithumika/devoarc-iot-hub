/// Build-time configuration. Every value comes from `--dart-define` (see README.md);
/// nothing environment-specific is hard-coded elsewhere in the app.
class AppConfig {
  const AppConfig({
    required this.environment,
    required this.apiBaseUrl,
    required this.coreVersion,
    required this.manifestSigningKey,
    this.modulesUrl = '',
  });

  factory AppConfig.fromEnvironment() => const AppConfig(
    environment: String.fromEnvironment('DEVOARC_ENV', defaultValue: 'development'),
    apiBaseUrl: String.fromEnvironment('DEVOARC_API_BASE_URL'),
    coreVersion: String.fromEnvironment('DEVOARC_CORE_VERSION', defaultValue: '1.0.0'),
    manifestSigningKey: String.fromEnvironment('DEVOARC_MANIFEST_PUBKEY'),
    modulesUrl: String.fromEnvironment('DEVOARC_MODULES_URL'),
  );

  /// development | staging | production
  final String environment;

  /// Base URL of the DevoArc platform API. Empty = cloud features are off and the app runs in
  /// local mode (devices are registered on this phone only). The platform backend was not found
  /// in the repository during the audit, so this is empty by default.
  final String apiBaseUrl;

  /// Version of this Core app, compared with a module manifest's `minimumCoreVersion`.
  final String coreVersion;

  /// Base64 Ed25519 public key used to verify remotely delivered module manifests. Public key
  /// only: the private signing key must never be in the app.
  final String manifestSigningKey;

  /// HTTPS URL of the published module catalogue (GitHub raw file, GitHub Release asset or the
  /// platform API). Empty = only modules bundled in the app. Requires [manifestSigningKey].
  final String modulesUrl;

  bool get remoteModulesEnabled => modulesUrl.isNotEmpty;

  bool get cloudEnabled => apiBaseUrl.isNotEmpty;
  bool get isProduction => environment == 'production';
}
