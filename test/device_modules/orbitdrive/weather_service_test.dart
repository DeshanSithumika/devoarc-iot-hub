import 'package:flutter_test/flutter_test.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/services/weather_service.dart';

void main() {
  test('parses an Open-Meteo current response (timeformat=unixtime)', () {
    const body =
        '{"latitude":6.93,"longitude":79.85,"current_units":{"time":"unixtime","temperature_2m":"°C"},'
        '"current":{"time":1795000000,"interval":900,"temperature_2m":29.4,"weather_code":3}}';
    final w = WeatherService.parse(body);
    expect(w.tempC, 29.4);
    expect(w.cond, 'cloudy');
    expect(w.ts, 1795000000);
  });
  test('WMO codes map to firmware condition names', () {
    expect(WeatherService.wmoToCondition(0).$1, 'clear');
    expect(WeatherService.wmoToCondition(2).$1, 'partly');
    expect(WeatherService.wmoToCondition(48).$1, 'fog');
    expect(WeatherService.wmoToCondition(63).$1, 'rain');
    expect(WeatherService.wmoToCondition(81).$1, 'rain');
    expect(WeatherService.wmoToCondition(75).$1, 'snow');
    expect(WeatherService.wmoToCondition(96).$1, 'storm');
    expect(WeatherService.wmoToCondition(7).$1, 'unknown');
  });
}
