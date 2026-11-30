class NotificationData {
  final int count;
  final String cat, app, caller, preview;
  final bool call;
  const NotificationData({this.count = 0, this.cat = 'none', this.app = '', this.call = false, this.caller = '', this.preview = ''});
  factory NotificationData.fromMap(Map<dynamic, dynamic> m) => NotificationData(
    count: (m['count'] as num?)?.toInt() ?? 0,
    cat: m['cat'] as String? ?? 'other',
    app: m['app'] as String? ?? '',
    call: m['call'] as bool? ?? false,
    caller: m['caller'] as String? ?? '',
    preview: m['preview'] as String? ?? '',
  );
  @override
  bool operator ==(Object other) =>
      other is NotificationData &&
      other.count == count &&
      other.cat == cat &&
      other.app == app &&
      other.call == call &&
      other.caller == caller &&
      other.preview == preview;
  @override
  int get hashCode => Object.hash(count, cat, app, call, caller, preview);
}
