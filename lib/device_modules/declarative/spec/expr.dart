/// Tiny, safe expression language used by declarative modules for conditions, values and labels.
///
///   literals    12  0.5  "text"  'text'  true  false  null
///   names       throttle  armed  link.connected   (state variables, decoded device fields, link info)
///   operators   !  -  *  /  %  +  -  <  <=  >  >=  ==  !=  &&  ||  ?:   ( + also joins text )
///   functions   bit(x, n)  min(a, b)  max(a, b)  clamp(x, lo, hi)  round(x)  floor(x)  abs(x)
///               fixed(x, digits)  choose(i, a, b, …)  has(name)
///
/// Expressions cannot loop, call out or change anything: evaluation is a pure function of a
/// variable lookup, so a module definition can never run code. Pure Dart (no Flutter), so the
/// publishing tools can validate expressions too.
library;

class ExprException implements Exception {
  ExprException(this.message);
  final String message;
  @override
  String toString() => message;
}

typedef Lookup = Object? Function(String name);

abstract class Expr {
  Object? eval(Lookup vars);

  /// Every variable name the expression reads (for validation).
  void names(Set<String> into);

  static final _cache = <String, Expr>{};

  /// Parses [source]; throws [ExprException] with a readable message on a syntax error.
  static Expr parse(String source) => _cache[source] ??= _Parser(source).parseAll();

  /// Parses a template such as `"Battery {round(pct)}%"`: text with `{expression}` parts.
  /// `{{` and `}}` produce literal braces.
  static Expr template(String source) {
    final parts = <Expr>[];
    final text = StringBuffer();
    var i = 0;
    while (i < source.length) {
      final c = source[i];
      if (c == '{' && i + 1 < source.length && source[i + 1] == '{') {
        text.write('{');
        i += 2;
      } else if (c == '}' && i + 1 < source.length && source[i + 1] == '}') {
        text.write('}');
        i += 2;
      } else if (c == '{') {
        final end = source.indexOf('}', i);
        if (end < 0) throw ExprException('Unclosed "{" in "$source"');
        if (text.isNotEmpty) parts.add(_Lit(text.toString()));
        text.clear();
        parts.add(parse(source.substring(i + 1, end)));
        i = end + 1;
      } else {
        text.write(c);
        i++;
      }
    }
    if (text.isNotEmpty || parts.isEmpty) parts.add(_Lit(text.toString()));
    return parts.length == 1 && parts.first is _Lit ? parts.first : _Concat(parts);
  }
}

// ---------------------------------------------------------------------------- values

bool truthy(Object? v) => switch (v) {
  null => false,
  bool b => b,
  num n => n != 0 && !n.isNaN,
  String s => s.isNotEmpty,
  _ => true,
};

num _num(Object? v, String what) {
  if (v is num) return v;
  if (v is bool) return v ? 1 : 0;
  if (v == null) return 0;
  throw ExprException('$what needs a number, got "$v"');
}

String show(Object? v) => switch (v) {
  null => '',
  double d when d == d.roundToDouble() && d.abs() < 1e15 => d.toInt().toString(),
  _ => '$v',
};

bool _eq(Object? a, Object? b) => (a is num && b is num) ? a == b : a == b;

// ---------------------------------------------------------------------------- AST

class _Lit extends Expr {
  _Lit(this.v);
  final Object? v;
  @override
  Object? eval(Lookup vars) => v;
  @override
  void names(Set<String> into) {}
}

class _Var extends Expr {
  _Var(this.name);
  final String name;
  @override
  Object? eval(Lookup vars) => vars(name);
  @override
  void names(Set<String> into) => into.add(name);
}

class _Concat extends Expr {
  _Concat(this.parts);
  final List<Expr> parts;
  @override
  Object? eval(Lookup vars) => parts.map((p) => show(p.eval(vars))).join();
  @override
  void names(Set<String> into) {
    for (final p in parts) {
      p.names(into);
    }
  }
}

class _Unary extends Expr {
  _Unary(this.op, this.e);
  final String op;
  final Expr e;
  @override
  Object? eval(Lookup vars) {
    final v = e.eval(vars);
    return op == '!' ? !truthy(v) : -_num(v, 'minus');
  }

  @override
  void names(Set<String> into) => e.names(into);
}

class _Binary extends Expr {
  _Binary(this.op, this.a, this.b);
  final String op;
  final Expr a, b;

  @override
  Object? eval(Lookup vars) {
    if (op == '&&') return truthy(a.eval(vars)) && truthy(b.eval(vars));
    if (op == '||') return truthy(a.eval(vars)) || truthy(b.eval(vars));
    final x = a.eval(vars), y = b.eval(vars);
    switch (op) {
      case '==':
        return _eq(x, y);
      case '!=':
        return !_eq(x, y);
      case '+':
        if (x is String || y is String) return show(x) + show(y);
        return _num(x, '+') + _num(y, '+');
    }
    final p = _num(x, op), q = _num(y, op);
    return switch (op) {
      '-' => p - q,
      '*' => p * q,
      '/' => q == 0 ? 0 : p / q,
      '%' => q == 0 ? 0 : p % q,
      '<' => p < q,
      '<=' => p <= q,
      '>' => p > q,
      '>=' => p >= q,
      _ => throw ExprException('Unknown operator $op'),
    };
  }

  @override
  void names(Set<String> into) {
    a.names(into);
    b.names(into);
  }
}

class _Cond extends Expr {
  _Cond(this.c, this.t, this.f);
  final Expr c, t, f;
  @override
  Object? eval(Lookup vars) => truthy(c.eval(vars)) ? t.eval(vars) : f.eval(vars);
  @override
  void names(Set<String> into) {
    c.names(into);
    t.names(into);
    f.names(into);
  }
}

class _Call extends Expr {
  _Call(this.fn, this.args) {
    final arity = _arity[fn];
    if (arity == null) throw ExprException('Unknown function $fn()');
    if (args.length < arity.$1 || (arity.$2 >= 0 && args.length > arity.$2)) {
      throw ExprException('$fn() takes ${arity.$1 == arity.$2 ? arity.$1 : '${arity.$1}+'} argument(s)');
    }
  }

  static const _arity = {
    'bit': (2, 2),
    'min': (2, 2),
    'max': (2, 2),
    'clamp': (3, 3),
    'round': (1, 1),
    'floor': (1, 1),
    'abs': (1, 1),
    'fixed': (2, 2),
    'choose': (2, -1),
    'has': (1, 1),
  };

  final String fn;
  final List<Expr> args;

  @override
  Object? eval(Lookup vars) {
    if (fn == 'has') {
      final a = args.first;
      return a is _Var ? vars(a.name) != null : a.eval(vars) != null;
    }
    if (fn == 'choose') {
      final i = _num(args.first.eval(vars), 'choose').toInt();
      return i >= 0 && i + 1 < args.length ? args[i + 1].eval(vars) : null;
    }
    final v = [for (final a in args) a.eval(vars)];
    num n(int i) => _num(v[i], '$fn()');
    return switch (fn) {
      'bit' => (n(0).toInt() >> n(1).toInt()) & 1 == 1,
      'min' => n(0) < n(1) ? n(0) : n(1),
      'max' => n(0) > n(1) ? n(0) : n(1),
      'clamp' => n(0) < n(1) ? n(1) : (n(0) > n(2) ? n(2) : n(0)),
      'round' => n(0).round(),
      'floor' => n(0).floor(),
      'abs' => n(0).abs(),
      'fixed' => n(0).toStringAsFixed(n(1).toInt().clamp(0, 6)),
      _ => null,
    };
  }

  @override
  void names(Set<String> into) {
    for (final a in args) {
      a.names(into);
    }
  }
}

// ---------------------------------------------------------------------------- parser

class _Parser {
  _Parser(this.src) : toks = _lex(src);
  final String src;
  final List<String> toks;
  int i = 0;

  static final _tok = RegExp(
    r'\s*(?:(\d+(?:\.\d+)?)|("(?:[^"\\]|\\.)*"|'
    r"'(?:[^'\\]|\\.)*')"
    r'|([A-Za-z_][A-Za-z0-9_.]*)|(&&|\|\||==|!=|<=|>=|[-+*/%<>!?:(),]))',
  );

  static List<String> _lex(String s) {
    final out = <String>[];
    var pos = 0;
    while (pos < s.length) {
      if (s.substring(pos).trim().isEmpty) break;
      final m = _tok.matchAsPrefix(s, pos);
      if (m == null) throw ExprException('Unexpected "${s.substring(pos).trim()[0]}" in "$s"');
      out.add(m.group(0)!.trim());
      pos = m.end;
    }
    return out;
  }

  String? get _peek => i < toks.length ? toks[i] : null;
  bool _eat(String t) {
    if (_peek != t) return false;
    i++;
    return true;
  }

  void _expect(String t) {
    if (!_eat(t)) throw ExprException('Expected "$t" in "$src"');
  }

  Expr parseAll() {
    if (toks.isEmpty) throw ExprException('Empty expression');
    final e = _ternary();
    if (i != toks.length) throw ExprException('Unexpected "${toks[i]}" in "$src"');
    return e;
  }

  Expr _ternary() {
    final c = _bin(0);
    if (!_eat('?')) return c;
    final t = _ternary();
    _expect(':');
    return _Cond(c, t, _ternary());
  }

  static const _levels = [
    ['||'],
    ['&&'],
    ['==', '!='],
    ['<', '<=', '>', '>='],
    ['+', '-'],
    ['*', '/', '%'],
  ];

  Expr _bin(int level) {
    if (level == _levels.length) return _unary();
    var e = _bin(level + 1);
    while (_peek != null && _levels[level].contains(_peek)) {
      final op = toks[i++];
      e = _Binary(op, e, _bin(level + 1));
    }
    return e;
  }

  Expr _unary() {
    if (_eat('!')) return _Unary('!', _unary());
    if (_eat('-')) return _Unary('-', _unary());
    return _primary();
  }

  Expr _primary() {
    final t = _peek;
    if (t == null) throw ExprException('Unexpected end of "$src"');
    i++;
    if (t == '(') {
      final e = _ternary();
      _expect(')');
      return e;
    }
    final c = t.codeUnitAt(0);
    if (c >= 48 && c <= 57) return _Lit(num.parse(t));
    if (t.startsWith('"') || t.startsWith("'")) {
      return _Lit(t.substring(1, t.length - 1).replaceAllMapped(RegExp(r'\\(.)'), (m) => m[1]!));
    }
    if (RegExp(r'^[A-Za-z_]').hasMatch(t)) {
      if (t == 'true') return _Lit(true);
      if (t == 'false') return _Lit(false);
      if (t == 'null') return _Lit(null);
      if (_eat('(')) {
        final args = <Expr>[];
        if (!_eat(')')) {
          do {
            args.add(_ternary());
          } while (_eat(','));
          _expect(')');
        }
        return _Call(t, args);
      }
      return _Var(t);
    }
    throw ExprException('Unexpected "$t" in "$src"');
  }
}
