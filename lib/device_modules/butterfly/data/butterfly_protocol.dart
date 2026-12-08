/// Bluetooth LE protocol of the DevoArc Bionic Butterfly (phone control).
/// Must match DevoArc-Bionic-Butterfly/firmware/libraries/ButterflyCore/src/bf_phone.h and bf_protocol.h.
library;

import 'dart:typed_data';

const kButterflyModuleId = 'devoarc.bionic_butterfly';
const kButterflyModel = 'ESP32-C3 SuperMini + nRF24L01+';

/// Every butterfly advertises a name starting with this, followed by 4 hex digits of its MAC.
const kButterflyNamePrefix = 'DevoArc Butterfly';

const kButterflyMagic = 0xB7;
const kButterflyProtocolVersion = 1;

/// The phone sends a control frame this often. The butterfly glides after 400 ms without one and
/// releases its servos after 2.5 s.
const kControlPeriod = Duration(milliseconds: 40);

abstract final class ButterflyUuids {
  static const service = '6f1a0001-7b8e-4d3c-9a51-b7e1f1a5b001';
  static const control = '6f1a0002-7b8e-4d3c-9a51-b7e1f1a5b001';
  static const status = '6f1a0003-7b8e-4d3c-9a51-b7e1f1a5b001';
}

const _flagArmed = 0x01;
const _flagGlide = 0x02;
const _statusRadioOk = 0x01;
const _statusRemoteLinked = 0x02;

/// What the pilot asks for. Stick values are normalised: [throttle] 0..1, [steer] and [pitch] -1..1.
class ButterflyControl {
  const ButterflyControl({this.throttle = 0, this.steer = 0, this.pitch = 0, this.armed = false, this.glide = false});

  static const idle = ButterflyControl();

  final double throttle;
  final double steer;
  final double pitch;
  final bool armed;
  final bool glide;

  ButterflyControl copyWith({double? throttle, double? steer, double? pitch, bool? armed, bool? glide}) => ButterflyControl(
    throttle: throttle ?? this.throttle,
    steer: steer ?? this.steer,
    pitch: pitch ?? this.pitch,
    armed: armed ?? this.armed,
    glide: glide ?? this.glide,
  );

  /// Throttle as sent on the wire (0..255).
  int get throttleByte => (throttle.clamp(0.0, 1.0) * 255).round();

  /// 6-byte `bf::ControlPacket`: magic, throttle u8, steer i8, pitch i8, flags u8, seq u8.
  Uint8List encode(int seq) {
    final b = ByteData(6)
      ..setUint8(0, kButterflyMagic)
      ..setUint8(1, throttleByte)
      ..setInt8(2, _axis(steer))
      ..setInt8(3, _axis(pitch))
      ..setUint8(4, (armed ? _flagArmed : 0) | (glide ? _flagGlide : 0))
      ..setUint8(5, seq & 0xFF);
    return b.buffer.asUint8List();
  }

  static int _axis(double v) => (v.clamp(-1.0, 1.0) * 127).round();

  @override
  bool operator ==(Object other) =>
      other is ButterflyControl &&
      other.throttle == throttle &&
      other.steer == steer &&
      other.pitch == pitch &&
      other.armed == armed &&
      other.glide == glide;

  @override
  int get hashCode => Object.hash(throttle, steer, pitch, armed, glide);
}

/// `bf::FlightState`, in wire order.
enum FlightState {
  disarmed('Disarmed'),
  flapping('Flapping'),
  glide('Gliding'),
  failsafeGlide('Signal lost: gliding'),
  failsafeCut('Signal lost: wings off'),
  lowBattery('Low battery');

  const FlightState(this.label);
  final String label;
}

/// `bf::Source`: who is flying the butterfly.
enum ControlSource { none, remote, phone }

/// 7-byte `bf::PhoneStatus` notification.
class ButterflyStatus {
  const ButterflyStatus({
    required this.version,
    required this.batteryMv,
    required this.state,
    required this.source,
    required this.radioOk,
    required this.remoteLinked,
  });

  final int version;
  final int batteryMv;
  final FlightState state;
  final ControlSource source;
  final bool radioOk;
  final bool remoteLinked;

  /// Null when the frame is not a butterfly status frame.
  static ButterflyStatus? decode(Uint8List bytes) {
    if (bytes.length < 7) return null;
    final b = ByteData.sublistView(bytes);
    if (b.getUint8(0) != kButterflyMagic) return null;
    final state = b.getUint8(4), source = b.getUint8(5), flags = b.getUint8(6);
    if (state >= FlightState.values.length || source >= ControlSource.values.length) return null;
    return ButterflyStatus(
      version: b.getUint8(1),
      batteryMv: b.getUint16(2, Endian.little),
      state: FlightState.values[state],
      source: ControlSource.values[source],
      radioOk: flags & _statusRadioOk != 0,
      remoteLinked: flags & _statusRemoteLinked != 0,
    );
  }

  /// False when no battery sense divider is fitted (the ADC then reads close to 0 V).
  bool get hasBattery => batteryMv >= 2500;
  double get batteryVolts => batteryMv / 1000;

  /// Rough 1S LiPo charge: 3.3 V empty, 4.2 V full.
  int? get batteryPct => hasBattery ? (((batteryMv - 3300) / 9).round()).clamp(0, 100) : null;

  bool get phoneInControl => source == ControlSource.phone;
  bool get remoteInControl => source == ControlSource.remote;
}
