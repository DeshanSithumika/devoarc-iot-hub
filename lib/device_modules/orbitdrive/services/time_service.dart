/// Time source for the device: the phone's clock and current time-zone offset (handles DST changes).
class TimeService {
  DateTime now() => DateTime.now();
  int get tzOffsetMinutes => DateTime.now().timeZoneOffset.inMinutes;
}
