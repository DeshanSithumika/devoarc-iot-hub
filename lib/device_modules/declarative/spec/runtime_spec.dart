/// Declarative module definition: the `runtime` section of a module manifest. Describes how to find
/// and talk to a device and what its control screen looks like, as data. The app's module player
/// (lib/device_modules/declarative) turns it into pairing, a live link and a screen.
///
/// Format reference: devoarc-modules/docs/MODULE_FORMAT.md. Pure Dart, so `tool/check_module.dart`
/// can validate a module before it is published.
library;

import 'expr.dart';

class SpecException implements Exception {
  SpecException(this.path, this.message);
  final String path;
  final String message;
  @override
  String toString() => '$path: $message';
}

typedef Json = Map<String, Object?>;

/// Icon names a module may use (Material icons the app ships). An icon chosen by an expression
/// that is not in this list shows a generic icon.
const iconNames = {
  'air',
  'arrow_back',
  'arrow_downward',
  'arrow_forward',
  'arrow_upward',
  'battery_alert',
  'battery_full',
  'battery_std',
  'bluetooth',
  'bolt',
  'camera',
  'check_circle',
  'dark_mode',
  'directions_car',
  'eco',
  'emergency',
  'error',
  'explore',
  'favorite',
  'flight',
  'flight_land',
  'flight_takeoff',
  'flutter_dash',
  'gps_fixed',
  'home',
  'info',
  'light_mode',
  'lightbulb',
  'lock',
  'lock_open',
  'mic',
  'music_note',
  'notifications',
  'pause',
  'play_arrow',
  'power_settings_new',
  'refresh',
  'rotate_left',
  'rotate_right',
  'sensors',
  'settings',
  'settings_remote',
  'speed',
  'star',
  'stop',
  'thermostat',
  'timer',
  'toys',
  'tune',
  'videocam',
  'volume_off',
  'volume_up',
  'warning',
  'water_drop',
  'wifi',
};

/// Variables the link provides to every expression.
const linkNames = {'link.connected', 'link.status'};

class RuntimeSpec {
  RuntimeSpec._({
    required this.transport,
    required this.state,
    required this.outputs,
    required this.inputs,
    required this.pairing,
    required this.onReconnect,
    required this.screen,
    required this.icon,
  });

  static const kind = 'declarative';

  /// Highest `specVersion` this app understands. A module that needs more says "update the app".
  static const supportedVersion = 1;

  final BleSpec transport;
  final Map<String, StateVar> state;
  final List<OutputFrame> outputs;
  final List<InputFrame> inputs;
  final PairingSpec pairing;
  final List<ReconnectRule> onReconnect;
  final List<WidgetSpec> screen;

  /// Module icon in the app's lists (one of [iconNames]).
  final String icon;

  /// Every name an expression may read: state variables, decoded fields (and their `…Label`), link info.
  late final Set<String> names = {
    ...state.keys,
    for (final f in inputs) ...f.fields.expand((x) => [x.name, if (x.labels != null) '${x.name}Label']),
    ...linkNames,
  };

  /// True when [json] is a declarative runtime section (any version).
  static bool isDeclarative(Object? json) => json is Map && json['kind'] == kind;

  /// Parses and validates; throws [SpecException] naming the first problem.
  static RuntimeSpec parse(Object? json) {
    final r = _obj(json, 'runtime');
    _keys(r, 'runtime', {'kind', 'specVersion', 'icon', 'transport', 'state', 'outputs', 'inputs', 'pairing', 'onReconnect', 'screen'});
    if (r['kind'] != kind) throw SpecException('runtime.kind', 'must be "$kind"');
    final v = r['specVersion'];
    if (v is! int || v < 1) throw SpecException('runtime.specVersion', 'must be a whole number ≥ 1');
    if (v > supportedVersion) {
      throw SpecException('runtime.specVersion', 'needs a newer version of the app (this app supports $supportedVersion)');
    }

    final state = <String, StateVar>{};
    final sj = _obj(r['state'] ?? <String, Object?>{}, 'runtime.state');
    for (final e in sj.entries) {
      _name(e.key, 'runtime.state');
      state[e.key] = StateVar._parse(e.key, e.value, 'runtime.state.${e.key}');
    }
    final spec = RuntimeSpec._(
      transport: BleSpec._parse(r['transport'], 'runtime.transport'),
      state: state,
      outputs: [
        for (final (i, o) in _list(r['outputs'] ?? const [], 'runtime.outputs').indexed) OutputFrame._parse(o, 'runtime.outputs[$i]'),
      ],
      inputs: [for (final (i, o) in _list(r['inputs'] ?? const [], 'runtime.inputs').indexed) InputFrame._parse(o, 'runtime.inputs[$i]')],
      pairing: PairingSpec._parse(r['pairing'] ?? <String, Object?>{}, 'runtime.pairing'),
      onReconnect: [
        for (final (i, o) in _list(r['onReconnect'] ?? const [], 'runtime.onReconnect').indexed)
          ReconnectRule._parse(o, 'runtime.onReconnect[$i]'),
      ],
      screen: [for (final (i, w) in _list(r['screen'], 'runtime.screen').indexed) WidgetSpec._parse(w, 'runtime.screen[$i]')],
      icon: r['icon'] == null ? 'toys' : _icon(r['icon'], 'runtime.icon'),
    );
    spec._checkNames();
    return spec;
  }

  void _checkNames() {
    final seen = <String>{};
    for (final f in inputs.expand((i) => i.fields)) {
      if (state.containsKey(f.name)) throw SpecException('runtime.inputs', '"${f.name}" is both a state variable and a device field');
      if (!seen.add(f.name)) throw SpecException('runtime.inputs', 'device field "${f.name}" is defined twice');
    }
    void check(Expr e, String path) {
      final used = <String>{};
      e.names(used);
      for (final n in used) {
        if (!names.contains(n)) throw SpecException(path, 'unknown name "$n" (known: ${names.join(', ')})');
      }
    }

    void stateRef(String n, String path, {Set<VarType>? types}) {
      final v = state[n];
      if (v == null) throw SpecException(path, 'unknown state variable "$n"');
      if (types != null && !types.contains(v.type)) throw SpecException(path, '"$n" must be ${types.map((t) => t.name).join(' or ')}');
    }

    for (final (i, o) in outputs.indexed) {
      for (final (j, f) in o.fields.indexed) {
        if (f.value != null) check(f.value!, 'runtime.outputs[$i].fields[$j]');
        for (final b in f.bits) {
          check(b.$1, 'runtime.outputs[$i].fields[$j].bits');
        }
      }
    }
    for (final (i, r) in pairing.require.indexed) {
      check(r.when, 'runtime.pairing.require[$i]');
    }
    for (final (i, r) in onReconnect.indexed) {
      for (final s in r.set.entries) {
        stateRef(s.key, 'runtime.onReconnect[$i].set');
        check(s.value, 'runtime.onReconnect[$i].set.${s.key}');
      }
    }
    void walk(WidgetSpec w) {
      for (final e in w.exprs.entries) {
        check(e.value, '${w.path}.${e.key}');
      }
      for (final b in w.binds.entries) {
        stateRef(b.value, '${w.path}.${b.key}', types: w.type == 'toggle' ? {VarType.bool} : {VarType.number});
      }
      for (final (k, a) in w.actions.indexed) {
        stateRef(a.$1, '${w.path}.actions[$k]');
        check(a.$2, '${w.path}.actions[$k].to');
      }
      w.items.forEach(walk);
      w.children.forEach(walk);
    }

    screen.forEach(walk);
  }
}

// ---------------------------------------------------------------------------- transport

class BleSpec {
  BleSpec._(this.service, this.namePrefix, this.connectTimeoutMs, this.reconnectDelayMs);
  final String service;

  /// Only devices whose advertised name starts with this are offered during pairing.
  final String namePrefix;
  final int connectTimeoutMs;
  final int reconnectDelayMs;

  static BleSpec _parse(Object? j, String path) {
    final m = _obj(j, path);
    _keys(m, path, {'type', 'service', 'namePrefix', 'connectTimeoutMs', 'reconnectDelayMs'});
    if (m['type'] != 'ble') throw SpecException('$path.type', 'only "ble" is supported in specVersion 1');
    return BleSpec._(
      _uuid(m['service'], '$path.service'),
      _str(m['namePrefix'], '$path.namePrefix'),
      _int(m['connectTimeoutMs'] ?? 12000, '$path.connectTimeoutMs', 2000, 60000),
      _int(m['reconnectDelayMs'] ?? 2000, '$path.reconnectDelayMs', 200, 60000),
    );
  }
}

// ---------------------------------------------------------------------------- state

enum VarType { number, bool, text }

class StateVar {
  StateVar._(this.name, this.type, this.initial, this.min, this.max);
  final String name;
  final VarType type;
  final Object? initial;
  final num? min, max;

  /// Coerces a value written by the UI or an action to this variable's type and range.
  Object? coerce(Object? v) => switch (type) {
    VarType.bool => truthy(v),
    VarType.text => show(v),
    VarType.number => () {
      var n = v is num ? v : (v is bool ? (v ? 1 : 0) : 0);
      if (min != null && n < min!) n = min!;
      if (max != null && n > max!) n = max!;
      return n;
    }(),
  };

  static StateVar _parse(String name, Object? j, String path) {
    final m = _obj(j, path);
    _keys(m, path, {'type', 'default', 'min', 'max'});
    final type = switch (m['type']) {
      'number' => VarType.number,
      'bool' => VarType.bool,
      'text' => VarType.text,
      _ => throw SpecException('$path.type', 'must be "number", "bool" or "text"'),
    };
    final min = m['min'] as num?, max = m['max'] as num?;
    if (min != null && max != null && min >= max) throw SpecException(path, 'min must be below max');
    final v = StateVar._(name, type, null, min, max);
    return StateVar._(
      name,
      type,
      v.coerce(m['default'] ?? (type == VarType.text ? '' : (type == VarType.bool ? false : (min != null && min > 0 ? min : 0)))),
      min,
      max,
    );
  }
}

// ---------------------------------------------------------------------------- frames

/// Wire types for frame fields. `bits` packs booleans into one byte.
const _sizes = {'u8': 1, 'i8': 1, 'u16le': 2, 'i16le': 2, 'u16be': 2, 'i16be': 2, 'u32le': 4, 'i32le': 4, 'bits': 1};

class OutField {
  OutField._(this.type, this.value, this.constant, this.counter, this.scale, this.bits);
  final String type;
  final Expr? value;
  final int? constant;
  final bool counter;
  final num scale;
  final List<(Expr, int)> bits;
  int get size => _sizes[type]!;
}

/// A frame the phone writes to a characteristic: every [periodMs], or on change when it is null.
class OutputFrame {
  OutputFrame._(this.characteristic, this.periodMs, this.withResponse, this.fields);
  final String characteristic;
  final int? periodMs;
  final bool withResponse;
  final List<OutField> fields;

  static OutputFrame _parse(Object? j, String path) {
    final m = _obj(j, path);
    _keys(m, path, {'characteristic', 'periodMs', 'withResponse', 'fields'});
    final fields = <OutField>[];
    for (final (i, f) in _list(m['fields'], '$path.fields').indexed) {
      final p = '$path.fields[$i]';
      final fm = _obj(f, p);
      _keys(fm, p, {'type', 'value', 'const', 'counter', 'scale', 'bits'});
      final type = _str(fm['type'], '$p.type');
      if (!_sizes.containsKey(type)) throw SpecException('$p.type', 'must be one of ${_sizes.keys.join(', ')}');
      final bits = <(Expr, int)>[];
      if (type == 'bits') {
        for (final (k, b) in _list(fm['bits'], '$p.bits').indexed) {
          final bm = _obj(b, '$p.bits[$k]');
          _keys(bm, '$p.bits[$k]', {'value', 'bit'});
          bits.add((_expr(bm['value'], '$p.bits[$k].value'), _int(bm['bit'], '$p.bits[$k].bit', 0, 7)));
        }
      }
      final sources = [fm.containsKey('value'), fm.containsKey('const'), fm['counter'] == true, type == 'bits'].where((x) => x).length;
      if (sources != 1) throw SpecException(p, 'needs exactly one of "value", "const", "counter": true, or type "bits"');
      fields.add(
        OutField._(
          type,
          fm.containsKey('value') ? _expr(fm['value'], '$p.value') : null,
          fm.containsKey('const') ? _int(fm['const'], '$p.const', -2147483648, 4294967295) : null,
          fm['counter'] == true,
          (fm['scale'] ?? 1) as num,
          bits,
        ),
      );
    }
    if (fields.isEmpty) throw SpecException('$path.fields', 'must not be empty');
    return OutputFrame._(
      _uuid(m['characteristic'], '$path.characteristic'),
      m['periodMs'] == null ? null : _int(m['periodMs'], '$path.periodMs', 20, 10000),
      m['withResponse'] == true,
      fields,
    );
  }
}

class InField {
  InField._(this.name, this.offset, this.type, this.scale, this.labels);
  final String name;
  final int offset;
  final String type;
  final num scale;
  final List<String>? labels;
}

/// A frame the device sends (notifications, plus one read on connect when [read] is set).
class InputFrame {
  InputFrame._(this.characteristic, this.notify, this.read, this.match, this.fields, this.minLength);
  final String characteristic;
  final bool notify, read;

  /// (offset, type, value) checks; frames that fail any are ignored.
  final List<(int, String, int)> match;
  final List<InField> fields;
  final int minLength;

  static InputFrame _parse(Object? j, String path) {
    final m = _obj(j, path);
    _keys(m, path, {'characteristic', 'notify', 'read', 'match', 'fields'});
    var minLen = 0;
    final match = <(int, String, int)>[];
    for (final (i, x) in _list(m['match'] ?? const [], '$path.match').indexed) {
      final p = '$path.match[$i]';
      final xm = _obj(x, p);
      _keys(xm, p, {'offset', 'type', 'equals'});
      final t = _inType(xm['type'] ?? 'u8', '$p.type');
      final off = _int(xm['offset'], '$p.offset', 0, 512);
      match.add((off, t, _int(xm['equals'], '$p.equals', -2147483648, 4294967295)));
      if (off + _sizes[t]! > minLen) minLen = off + _sizes[t]!;
    }
    final fields = <InField>[];
    for (final (i, x) in _list(m['fields'], '$path.fields').indexed) {
      final p = '$path.fields[$i]';
      final xm = _obj(x, p);
      _keys(xm, p, {'name', 'offset', 'type', 'scale', 'labels'});
      final name = _name(_str(xm['name'], '$p.name'), '$p.name');
      final t = _inType(xm['type'] ?? 'u8', '$p.type');
      final off = _int(xm['offset'], '$p.offset', 0, 512);
      if (off + _sizes[t]! > minLen) minLen = off + _sizes[t]!;
      final labels = xm['labels'] == null ? null : [for (final l in _list(xm['labels'], '$p.labels')) _str(l, '$p.labels')];
      fields.add(InField._(name, off, t, (xm['scale'] ?? 1) as num, labels));
    }
    final notify = m['notify'] != false, read = m['read'] == true;
    if (!notify && !read) throw SpecException(path, 'needs "notify" or "read"');
    return InputFrame._(_uuid(m['characteristic'], '$path.characteristic'), notify, read, match, fields, minLen);
  }

  static String _inType(Object? t, String path) {
    final s = _str(t, path);
    if (!_sizes.containsKey(s) || s == 'bits') {
      throw SpecException(path, 'must be one of ${_sizes.keys.where((k) => k != 'bits').join(', ')}');
    }
    return s;
  }
}

// ---------------------------------------------------------------------------- pairing & rules

class PairingSpec {
  PairingSpec._(this.instructions, this.require);
  final String instructions;

  /// Conditions checked on the first status frame; pairing fails with the message if one is false.
  final List<({Expr when, String message})> require;

  static PairingSpec _parse(Object? j, String path) {
    final m = _obj(j, path);
    _keys(m, path, {'instructions', 'require'});
    return PairingSpec._(m['instructions'] == null ? '' : _str(m['instructions'], '$path.instructions'), [
      for (final (i, x) in _list(m['require'] ?? const [], '$path.require').indexed)
        () {
          final xm = _obj(x, '$path.require[$i]');
          _keys(xm, '$path.require[$i]', {'when', 'message'});
          return (when: _expr(xm['when'], '$path.require[$i].when'), message: _str(xm['message'], '$path.require[$i].message'));
        }(),
    ]);
  }
}

/// Applied when the link comes back after being down for at least [lostMs].
class ReconnectRule {
  ReconnectRule._(this.lostMs, this.set);
  final int lostMs;
  final Map<String, Expr> set;

  static ReconnectRule _parse(Object? j, String path) {
    final m = _obj(j, path);
    _keys(m, path, {'ifLostMs', 'set'});
    return ReconnectRule._(_int(m['ifLostMs'] ?? 0, '$path.ifLostMs', 0, 3600000), {
      for (final e in _obj(m['set'], '$path.set').entries) e.key: _expr(e.value, '$path.set.${e.key}'),
    });
  }
}

// ---------------------------------------------------------------------------- screen

/// Widget catalogue of specVersion 1, with each type's properties:
/// e = expression, t = template text, b = state binding, s = plain string, n = number, k = bool.
const widgetProps = <String, Map<String, String>>{
  'row': {'children': 'list', 'expand': 'k', 'visible': 'e'},
  'column': {'children': 'list', 'visible': 'e'},
  'card': {'children': 'list', 'visible': 'e'},
  'status': {'items': 'list', 'visible': 'e'},
  'pill': {'text': 't', 'tone': 'e', 'icon': 's', 'visible': 'e'},
  'banner': {'text': 't', 'tone': 'e', 'icon': 's', 'visible': 'e'},
  'text': {'text': 't', 'style': 's', 'visible': 'e'},
  'stat': {'value': 't', 'label': 't', 'icon': 's', 'tone': 'e', 'visible': 'e'},
  'slider': {'bind': 'b', 'label': 't', 'display': 't', 'vertical': 'k', 'enabled': 'e', 'visible': 'e'},
  'joystick': {'x': 'b', 'y': 'b', 'label': 't', 'size': 'n', 'enabled': 'e', 'visible': 'e'},
  'toggle': {'bind': 'b', 'label': 't', 'enabled': 'e', 'visible': 'e'},
  'button': {
    'label': 't',
    'icon': 'e',
    'style': 's',
    'highlight': 'e',
    'enabled': 'e',
    'actions': 'actions',
    'haptic': 's',
    'visible': 'e',
  },
  'spacer': {'size': 'n'},
};

const _required = <String, List<String>>{
  'row': ['children'],
  'column': ['children'],
  'card': ['children'],
  'status': ['items'],
  'pill': ['text'],
  'banner': ['text'],
  'text': ['text'],
  'stat': ['value', 'label'],
  'slider': ['bind'],
  'joystick': ['x', 'y'],
  'toggle': ['bind', 'label'],
  'button': ['label', 'actions'],
};

class WidgetSpec {
  WidgetSpec._(this.type, this.path, this.props, this.exprs, this.binds, this.actions, this.children, this.items);
  final String type;
  final String path;

  /// Plain properties (strings, numbers, booleans).
  final Json props;
  final Map<String, Expr> exprs;
  final Map<String, String> binds;
  final List<(String, Expr)> actions;
  final List<WidgetSpec> children;
  final List<WidgetSpec> items;

  Expr? operator [](String key) => exprs[key];

  static WidgetSpec _parse(Object? j, String path) {
    final m = _obj(j, path);
    final type = _str(m['type'], '$path.type');
    final allowed = widgetProps[type];
    if (allowed == null) throw SpecException('$path.type', 'unknown widget "$type" (known: ${widgetProps.keys.join(', ')})');
    _keys(m, path, {'type', ...allowed.keys});
    for (final r in _required[type] ?? const <String>[]) {
      if (!m.containsKey(r)) throw SpecException(path, '"$type" needs "$r"');
    }
    final props = <String, Object?>{}, exprs = <String, Expr>{}, binds = <String, String>{};
    final actions = <(String, Expr)>[];
    var children = <WidgetSpec>[], items = <WidgetSpec>[];
    for (final e in m.entries) {
      if (e.key == 'type') continue;
      final p = '$path.${e.key}';
      switch (allowed[e.key]!) {
        case 'e':
          exprs[e.key] = _expr(e.value, p);
        case 't':
          exprs[e.key] = _template(e.value, p);
        case 'b':
          binds[e.key] = _str(e.value, p);
        case 's':
          props[e.key] = e.key == 'icon' ? _icon(e.value, p) : _str(e.value, p);
        case 'n':
          props[e.key] = _num(e.value, p);
        case 'k':
          if (e.value is! bool) throw SpecException(p, 'must be true or false');
          props[e.key] = e.value;
        case 'actions':
          for (final (i, a) in _list(e.value, p).indexed) {
            final am = _obj(a, '$p[$i]');
            _keys(am, '$p[$i]', {'set', 'to'});
            actions.add((_str(am['set'], '$p[$i].set'), _expr(am['to'], '$p[$i].to')));
          }
        case 'list':
          final list = [for (final (i, c) in _list(e.value, p).indexed) _parse(c, '$p[$i]')];
          if (e.key == 'items') {
            if (list.any((w) => w.type != 'pill')) throw SpecException(p, 'status items must be "pill" widgets');
            items = list;
          } else {
            children = list;
          }
      }
    }
    return WidgetSpec._(type, path, props, exprs, binds, actions, children, items);
  }
}

// ---------------------------------------------------------------------------- helpers

Json _obj(Object? v, String path) {
  if (v is Map) return v.cast<String, Object?>();
  throw SpecException(path, 'must be an object');
}

List<Object?> _list(Object? v, String path) {
  if (v is List) return v;
  throw SpecException(path, 'must be a list');
}

String _str(Object? v, String path) {
  if (v is String && v.isNotEmpty) return v;
  throw SpecException(path, 'must be non-empty text');
}

num _num(Object? v, String path) {
  if (v is num) return v;
  throw SpecException(path, 'must be a number');
}

int _int(Object? v, String path, int min, int max) {
  if (v is int && v >= min && v <= max) return v;
  throw SpecException(path, 'must be a whole number from $min to $max');
}

String _icon(Object? v, String path) {
  final s = _str(v, path);
  if (!iconNames.contains(s)) throw SpecException(path, 'unknown icon "$s" (known: ${iconNames.join(', ')})');
  return s;
}

final _nameRe = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');
String _name(String v, String path) {
  if (!_nameRe.hasMatch(v) || const {'true', 'false', 'null'}.contains(v)) throw SpecException(path, '"$v" is not a valid name');
  return v;
}

final _uuidRe = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');
String _uuid(Object? v, String path) {
  final s = _str(v, path);
  if (!_uuidRe.hasMatch(s)) throw SpecException(path, 'must be a 128-bit UUID');
  return s.toLowerCase();
}

Expr _expr(Object? v, String path) {
  if (v is bool || v is num) return Expr.parse('$v');
  try {
    return Expr.parse(_str(v, path));
  } on ExprException catch (e) {
    throw SpecException(path, e.message);
  }
}

Expr _template(Object? v, String path) {
  try {
    return Expr.template(_str(v, path));
  } on ExprException catch (e) {
    throw SpecException(path, e.message);
  }
}

void _keys(Json m, String path, Set<String> allowed) {
  for (final k in m.keys) {
    if (!allowed.contains(k)) throw SpecException(path, 'unknown property "$k" (allowed: ${allowed.join(', ')})');
  }
}
