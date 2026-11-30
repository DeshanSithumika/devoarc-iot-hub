class RecordingFile {
  final String id; // e.g. BODY0007.AVI
  final int size;
  final DateTime? modified;
  final bool recording;

  const RecordingFile({required this.id, required this.size, required this.modified, required this.recording});

  factory RecordingFile.fromJson(Map<String, dynamic> j) {
    final m = (j['modified'] as num?)?.toInt() ?? 0;
    return RecordingFile(
      id: j['id'] as String,
      size: (j['size'] as num?)?.toInt() ?? 0,
      modified: m > 0 ? DateTime.fromMillisecondsSinceEpoch(m * 1000) : null,
      recording: j['recording'] as bool? ?? false,
    );
  }

  String get sizeLabel {
    if (size >= 1024 * 1024) return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
    if (size >= 1024) return '${(size / 1024).toStringAsFixed(0)} KB';
    return '$size B';
  }
}
