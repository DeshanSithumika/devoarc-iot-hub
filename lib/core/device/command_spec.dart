/// Declarative command definitions (delivered in a module manifest) and validation. A module
/// validates every outgoing command against its definition before it reaches the transport, so a
/// malformed or out-of-range value is rejected in the app rather than by the hardware.
library;

enum ParamType { integer, number, boolean, string }

class ParamSpec {
  const ParamSpec({required this.name, required this.type, this.min, this.max, this.maxLength, this.required = true, this.allowed});

  factory ParamSpec.fromJson(Map<String, Object?> j) => ParamSpec(
    name: j['name']! as String,
    type: ParamType.values.byName(j['type']! as String),
    min: (j['min'] as num?),
    max: (j['max'] as num?),
    maxLength: j['maxLength'] as int?,
    required: j['required'] as bool? ?? true,
    allowed: (j['allowed'] as List<Object?>?)?.toList(),
  );

  final String name;
  final ParamType type;
  final num? min, max;
  final int? maxLength;
  final bool required;
  final List<Object?>? allowed;

  Map<String, Object?> toJson() => {
    'name': name,
    'type': type.name,
    if (min != null) 'min': min,
    if (max != null) 'max': max,
    if (maxLength != null) 'maxLength': maxLength,
    if (!required) 'required': false,
    if (allowed != null) 'allowed': allowed,
  };

  String? validate(Object? v) {
    if (v == null) return required ? '$name is required' : null;
    switch (type) {
      case ParamType.integer:
        if (v is! int) return '$name must be a whole number';
      case ParamType.number:
        if (v is! num || (v is double && !v.isFinite)) return '$name must be a number';
      case ParamType.boolean:
        if (v is! bool) return '$name must be true or false';
      case ParamType.string:
        if (v is! String) return '$name must be text';
        if (maxLength != null && v.length > maxLength!) return '$name is longer than $maxLength characters';
    }
    if (v is num) {
      if (min != null && v < min!) return '$name must be at least $min';
      if (max != null && v > max!) return '$name must be at most $max';
    }
    if (allowed != null && !allowed!.contains(v)) return '$name must be one of ${allowed!.join(', ')}';
    return null;
  }
}

class CommandSpec {
  const CommandSpec({required this.name, this.params = const [], this.description = ''});

  factory CommandSpec.fromJson(Map<String, Object?> j) => CommandSpec(
    name: j['name']! as String,
    description: j['description'] as String? ?? '',
    params: [for (final p in (j['params'] as List<Object?>? ?? const [])) ParamSpec.fromJson((p! as Map).cast<String, Object?>())],
  );

  final String name;
  final String description;
  final List<ParamSpec> params;

  Map<String, Object?> toJson() => {
    'name': name,
    if (description.isNotEmpty) 'description': description,
    if (params.isNotEmpty) 'params': [for (final p in params) p.toJson()],
  };

  /// Returns null when [args] are valid, otherwise the first problem found.
  String? validate(Map<String, Object?> args) {
    final known = {for (final p in params) p.name};
    for (final k in args.keys) {
      if (!known.contains(k)) return 'Unknown parameter "$k" for $name';
    }
    for (final p in params) {
      final err = p.validate(args[p.name]);
      if (err != null) return err;
    }
    return null;
  }
}

/// Validates commands against the set a device model declares. Unknown commands are rejected:
/// the app only sends what the hardware protocol is documented to support.
class CommandValidator {
  CommandValidator(Iterable<CommandSpec> specs) : _specs = {for (final s in specs) s.name: s};
  final Map<String, CommandSpec> _specs;

  bool supports(String command) => _specs.containsKey(command);

  String? validate(String command, Map<String, Object?> args) {
    final spec = _specs[command];
    if (spec == null) return 'Command $command is not supported by this device';
    return spec.validate(args);
  }
}
