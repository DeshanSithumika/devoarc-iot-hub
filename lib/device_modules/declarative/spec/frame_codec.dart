/// Turns state into output frames and device frames into named values, as a module's `runtime`
/// describes. Pure Dart.
library;

import 'dart:typed_data';

import 'expr.dart';
import 'runtime_spec.dart';

abstract final class FrameCodec {
  static const _ranges = {
    'u8': (0, 0xFF),
    'i8': (-0x80, 0x7F),
    'u16le': (0, 0xFFFF),
    'u16be': (0, 0xFFFF),
    'i16le': (-0x8000, 0x7FFF),
    'i16be': (-0x8000, 0x7FFF),
    'u32le': (0, 0xFFFFFFFF),
    'i32le': (-0x80000000, 0x7FFFFFFF),
  };

  /// Encodes [frame]; [seq] feeds `counter` fields (wrapped to the field's size).
  static Uint8List encode(OutputFrame frame, Lookup vars, int seq) {
    final b = ByteData(frame.fields.fold(0, (n, f) => n + f.size));
    var off = 0;
    for (final f in frame.fields) {
      if (f.type == 'bits') {
        var byte = 0;
        for (final (e, bit) in f.bits) {
          if (truthy(e.eval(vars))) byte |= 1 << bit;
        }
        b.setUint8(off, byte);
      } else {
        final int raw;
        if (f.constant != null) {
          raw = f.constant!;
        } else if (f.counter) {
          raw = seq;
        } else {
          final v = f.value!.eval(vars);
          final n = v is num ? v : (v is bool ? (v ? 1 : 0) : 0);
          raw = (n * f.scale).round();
        }
        _write(b, off, f.type, f.counter ? _wrap(raw, f.type) : _clamp(raw, f.type));
      }
      off += f.size;
    }
    return b.buffer.asUint8List();
  }

  /// Decodes [bytes] into `{name: value, nameLabel: label}`; null when the frame does not match.
  static Map<String, Object?>? decode(InputFrame frame, Uint8List bytes) {
    if (bytes.length < frame.minLength) return null;
    final b = ByteData.sublistView(bytes);
    for (final (off, type, want) in frame.match) {
      if (_read(b, off, type) != want) return null;
    }
    final out = <String, Object?>{};
    for (final f in frame.fields) {
      final raw = _read(b, f.offset, f.type);
      out[f.name] = f.scale == 1 ? raw : raw * f.scale;
      final labels = f.labels;
      if (labels != null) out['${f.name}Label'] = raw >= 0 && raw < labels.length ? labels[raw] : '$raw';
    }
    return out;
  }

  static int _clamp(int v, String type) {
    final (lo, hi) = _ranges[type]!;
    return v < lo ? lo : (v > hi ? hi : v);
  }

  static int _wrap(int v, String type) {
    final (lo, hi) = _ranges[type]!;
    final span = hi - lo + 1;
    return (v - lo) % span + lo;
  }

  static void _write(ByteData b, int off, String type, int v) {
    switch (type) {
      case 'u8':
        b.setUint8(off, v);
      case 'i8':
        b.setInt8(off, v);
      case 'u16le':
        b.setUint16(off, v, Endian.little);
      case 'u16be':
        b.setUint16(off, v);
      case 'i16le':
        b.setInt16(off, v, Endian.little);
      case 'i16be':
        b.setInt16(off, v);
      case 'u32le':
        b.setUint32(off, v, Endian.little);
      case 'i32le':
        b.setInt32(off, v, Endian.little);
    }
  }

  static int _read(ByteData b, int off, String type) => switch (type) {
    'u8' => b.getUint8(off),
    'i8' => b.getInt8(off),
    'u16le' => b.getUint16(off, Endian.little),
    'u16be' => b.getUint16(off),
    'i16le' => b.getInt16(off, Endian.little),
    'i16be' => b.getInt16(off),
    'u32le' => b.getUint32(off, Endian.little),
    'i32le' => b.getInt32(off, Endian.little),
    _ => throw ArgumentError(type),
  };
}
