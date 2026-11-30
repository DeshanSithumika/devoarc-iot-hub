class WeatherData {
  final double tempC;
  final String cond; // firmware condition name
  final String text; // human-readable
  final int ts; // observation time, unix seconds (UTC)
  const WeatherData({required this.tempC, required this.cond, required this.text, required this.ts});
  DateTime get time => DateTime.fromMillisecondsSinceEpoch(ts * 1000);
}
