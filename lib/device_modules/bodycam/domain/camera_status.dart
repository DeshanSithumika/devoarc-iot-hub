class CameraStatus {
  final String device;
  final String version;
  final String state; // BOOT | READY | RECORDING | ERROR_SD | ERROR_CAMERA
  final bool recording;
  final bool storageLow;
  final String currentFile;
  final int segmentSeconds;
  final int sessionSeconds;
  final int sessionSegments;
  final double fps;
  final int targetFps;
  final String framesize;
  final int quality;
  final bool sdMounted;
  final int sdTotalMB;
  final int sdFreeMB;
  final String power;
  final int uptimeSeconds;
  final int clients;
  final bool timeSynced;
  final String error;
  final NetworkStatus network;

  const CameraStatus({
    required this.device,
    required this.version,
    required this.state,
    required this.recording,
    required this.storageLow,
    required this.currentFile,
    required this.segmentSeconds,
    required this.sessionSeconds,
    required this.sessionSegments,
    required this.fps,
    required this.targetFps,
    required this.framesize,
    required this.quality,
    required this.sdMounted,
    required this.sdTotalMB,
    required this.sdFreeMB,
    required this.power,
    required this.uptimeSeconds,
    required this.clients,
    required this.timeSynced,
    required this.error,
    this.network = const NetworkStatus(),
  });

  bool get isError => state.startsWith('ERROR');

  factory CameraStatus.fromJson(Map<String, dynamic> j) {
    final sd = (j['sd'] as Map?)?.cast<String, dynamic>() ?? const {};
    int i(dynamic v) => (v as num?)?.toInt() ?? 0;
    return CameraStatus(
      device: j['device'] as String? ?? '',
      version: j['version'] as String? ?? '',
      state: j['state'] as String? ?? 'UNKNOWN',
      recording: j['recording'] as bool? ?? false,
      storageLow: j['storageLow'] as bool? ?? false,
      currentFile: j['currentFile'] as String? ?? '',
      segmentSeconds: i(j['segmentSeconds']),
      sessionSeconds: i(j['sessionSeconds']),
      sessionSegments: i(j['sessionSegments']),
      fps: (j['fps'] as num?)?.toDouble() ?? 0,
      targetFps: i(j['targetFps']),
      framesize: j['framesize'] as String? ?? '',
      quality: i(j['quality']),
      sdMounted: sd['mounted'] as bool? ?? false,
      sdTotalMB: i(sd['totalMB']),
      sdFreeMB: i(sd['freeMB']),
      power: j['power'] as String? ?? 'external',
      uptimeSeconds: i(j['uptimeSeconds']),
      clients: i(j['clients']),
      timeSynced: j['timeSynced'] as bool? ?? false,
      error: j['error'] as String? ?? '',
      network: NetworkStatus.fromJson((j['network'] as Map?)?.cast<String, dynamic>() ?? const {}),
    );
  }
}

class CameraSettings {
  final String framesize;
  final int quality;
  final int fps;
  final List<String> framesizes;

  const CameraSettings({
    required this.framesize,
    required this.quality,
    required this.fps,
    this.framesizes = const ['QVGA', 'VGA', 'SVGA', 'XGA', 'HD'],
  });

  factory CameraSettings.fromJson(Map<String, dynamic> j) => CameraSettings(
    framesize: j['framesize'] as String? ?? 'VGA',
    quality: (j['quality'] as num?)?.toInt() ?? 12,
    fps: (j['fps'] as num?)?.toInt() ?? 12,
    framesizes: (j['framesizes'] as List?)?.cast<String>() ?? const ['QVGA', 'VGA', 'SVGA', 'XGA', 'HD'],
  );

  Map<String, dynamic> toJson() => {'framesize': framesize, 'quality': quality, 'fps': fps};
}

/// Camera networking: its own AP, plus an optional joined hotspot / router (STA).
class NetworkStatus {
  final String mode; // AP | AP+STA
  final String apSsid;
  final String staSsid;
  final bool staConnected;
  final String staIp;

  const NetworkStatus({this.mode = 'AP', this.apSsid = '', this.staSsid = '', this.staConnected = false, this.staIp = ''});

  factory NetworkStatus.fromJson(Map<String, dynamic> j) => NetworkStatus(
    mode: j['mode'] as String? ?? 'AP',
    apSsid: j['apSsid'] as String? ?? '',
    staSsid: j['staSsid'] as String? ?? '',
    staConnected: j['staConnected'] as bool? ?? false,
    staIp: j['staIp'] as String? ?? '',
  );
}
