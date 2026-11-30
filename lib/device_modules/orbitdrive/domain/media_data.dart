class MediaData {
  final String title, artist, app;
  final bool playing;
  const MediaData({this.title = '', this.artist = '', this.playing = false, this.app = ''});
  bool get isEmpty => title.isEmpty && artist.isEmpty;
  factory MediaData.fromMap(Map<dynamic, dynamic> m) => MediaData(
    title: m['title'] as String? ?? '',
    artist: m['artist'] as String? ?? '',
    playing: m['playing'] as bool? ?? false,
    app: m['app'] as String? ?? '',
  );
  @override
  bool operator ==(Object other) => other is MediaData && other.title == title && other.artist == artist && other.playing == playing;
  @override
  int get hashCode => Object.hash(title, artist, playing);
}
