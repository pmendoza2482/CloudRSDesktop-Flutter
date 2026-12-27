import 'package:flutter/material.dart';
import 'package:html/dom.dart' as dom;

/// Subconjunto de CSS que usan las plantillas de ticket del backend:
/// selectores de etiqueta/clase/id con descendientes, `:first-child`/`:last-child`, agrupados con coma,
/// especificidad y orden de aparición. Se ignoran los bloques `@media`.

// ------------------------------------------------------------------ valores

/// Dimensión CSS: `auto`, px, % o `calc(P% - Npx)`.
class Dim {
  const Dim.auto() : px = null, pct = null, off = 0;
  const Dim.px(double v) : px = v, pct = null, off = 0;
  const Dim.pct(double v, [this.off = 0]) : pct = v, px = null;
  final double? px, pct;
  final double off;
  bool get esAuto => px == null && pct == null;
  bool get esPct => pct != null;
  double? resolver(double disponible) {
    if (px != null) return px;
    if (pct != null) return pct! / 100 * disponible + off;
    return null;
  }
}

/// Longitud en px (px, mm, pt, em, rem, número sin unidad = 0). Null si no es una longitud.
double? longitud(String v, double fs, {double? baseEm}) {
  v = v.trim().toLowerCase();
  if (v == '0') return 0;
  final m = RegExp(r'^(-?[\d.]+)(px|mm|pt|em|rem|%)?$').firstMatch(v);
  if (m == null) return null;
  final n = double.tryParse(m.group(1)!);
  if (n == null) return null;
  return switch (m.group(2)) {
    'px' => n,
    'mm' => n * 96 / 25.4,
    'pt' => n * 96 / 72,
    'em' => n * (baseEm ?? fs),
    'rem' => n * 16,
    '%' => baseEm != null ? n / 100 * baseEm : null,
    _ => null,
  };
}

Dim parseDim(String v, double fs) {
  v = v.trim().toLowerCase();
  if (v == 'auto' || v.isEmpty) return const Dim.auto();
  final c = RegExp(r'^calc\(\s*([\d.]+)%\s*([+-])\s*([\d.]+)(px|mm)\s*\)$')
      .firstMatch(v);
  if (c != null) {
    var off = longitud('${c.group(3)}${c.group(4)}', fs) ?? 0;
    if (c.group(2) == '-') off = -off;
    return Dim.pct(double.parse(c.group(1)!), off);
  }
  if (v.endsWith('%')) {
    final n = double.tryParse(v.substring(0, v.length - 1));
    return n == null ? const Dim.auto() : Dim.pct(n);
  }
  final l = longitud(v, fs);
  return l == null ? const Dim.auto() : Dim.px(l);
}

const _nombres = <String, int>{
  'black': 0xFF000000,
  'white': 0xFFFFFFFF,
  'red': 0xFFFF0000,
  'gray': 0xFF808080,
  'grey': 0xFF808080,
  'silver': 0xFFC0C0C0,
  'transparent': 0x00000000,
};

Color? parseColor(String v, Color actual) {
  v = v.trim().toLowerCase();
  if (v == 'currentcolor') return actual;
  if (_nombres.containsKey(v)) return Color(_nombres[v]!);
  final h = RegExp(r'^#([0-9a-f]{3}|[0-9a-f]{6})$').firstMatch(v);
  if (h != null) {
    var x = h.group(1)!;
    if (x.length == 3) x = x.split('').map((c) => '$c$c').join();
    return Color(0xFF000000 | int.parse(x, radix: 16));
  }
  final r = RegExp(
    r'^rgba?\(\s*([\d.]+)[ ,]+([\d.]+)[ ,]+([\d.]+)(?:[ ,/]+([\d.]+))?\s*\)$',
  ).firstMatch(v);
  if (r != null) {
    return Color.fromRGBO(
      double.parse(r.group(1)!).round(),
      double.parse(r.group(2)!).round(),
      double.parse(r.group(3)!).round(),
      r.group(4) == null ? 1 : double.parse(r.group(4)!),
    );
  }
  return null;
}

// ------------------------------------------------------------------- reglas

class _Compuesto {
  _Compuesto(this.tag, this.clases, this.id, this.pseudo);
  final String? tag, id;
  final List<String> clases, pseudo;
}

class _Regla {
  _Regla(this.sel, this.esp, this.orden, this.decl);
  final List<_Compuesto> sel;
  final int esp, orden;
  final Map<String, String> decl;
}

List<String> _tokens(String v) {
  final out = <String>[];
  final b = StringBuffer();
  var prof = 0;
  for (final c in v.trim().split('')) {
    if (c == '(') prof++;
    if (c == ')') prof--;
    if (c == ' ' && prof == 0) {
      if (b.isNotEmpty) out.add(b.toString());
      b.clear();
    } else {
      b.write(c);
    }
  }
  if (b.isNotEmpty) out.add(b.toString());
  return out;
}

void _lados(String prop, String v, Map<String, String> o) {
  final t = _tokens(v);
  if (t.isEmpty) return;
  final top = t[0];
  final right = t.length > 1 ? t[1] : top;
  final bottom = t.length > 2 ? t[2] : top;
  final left = t.length > 3 ? t[3] : right;
  o['$prop-top'] = top;
  o['$prop-right'] = right;
  o['$prop-bottom'] = bottom;
  o['$prop-left'] = left;
}

void _borde(List<String> lados, String v, Map<String, String> o) {
  var ancho = '', estilo = '', color = '';
  for (final t in _tokens(v)) {
    if (const {
      'none',
      'solid',
      'dashed',
      'dotted',
      'double',
      'inset',
      'hidden',
    }.contains(t)) {
      estilo = t;
    } else if (const {'thin', 'medium', 'thick'}.contains(t) ||
        RegExp(r'^[\d.]+(px|mm|pt|em)?$').hasMatch(t)) {
      ancho = t;
    } else {
      color = t;
    }
  }
  if (estilo == 'none' || estilo == 'hidden') ancho = '0';
  for (final l in lados) {
    o['border-$l-width'] = ancho.isEmpty ? 'medium' : ancho;
    o['border-$l-style'] = estilo.isEmpty ? 'none' : estilo;
    o['border-$l-color'] = color.isEmpty ? 'currentcolor' : color;
  }
}

void _declaracion(String k, String v, Map<String, String> o) {
  switch (k) {
    case 'margin' || 'padding':
      _lados(k, v, o);
    case 'border':
      _borde(['top', 'right', 'bottom', 'left'], v, o);
    case 'border-top' || 'border-bottom' || 'border-left' || 'border-right':
      _borde([k.substring(7)], v, o);
    case 'font':
      for (final t in _tokens(v)) {
        if (RegExp(r'^[\d.]+(px|pt|em|rem|%)$').hasMatch(t)) {
          o['font-size'] = t;
        } else if (t == 'bold') {
          o['font-weight'] = 'bold';
        }
      }
    case 'background':
      o['background-color'] = v;
    default:
      o[k] = v;
  }
}

Map<String, String> parseDeclaraciones(String texto) {
  final o = <String, String>{};
  for (final d in texto.split(';')) {
    final i = d.indexOf(':');
    if (i < 0) continue;
    final k = d.substring(0, i).trim().toLowerCase();
    final v = d.substring(i + 1).replaceAll('!important', '').trim();
    if (k.isNotEmpty && v.isNotEmpty) _declaracion(k, v, o);
  }
  return o;
}

/// Quita comentarios y bloques `@...{...}` (por ejemplo `@media print`).
String _sinAtReglas(String css) {
  css = css.replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), '');
  final b = StringBuffer();
  var i = 0;
  while (i < css.length) {
    if (css[i] == '@') {
      final llave = css.indexOf('{', i);
      final punto = css.indexOf(';', i);
      if (llave < 0 || (punto >= 0 && punto < llave)) {
        i = punto < 0 ? css.length : punto + 1;
        continue;
      }
      var prof = 0;
      var j = llave;
      for (; j < css.length; j++) {
        if (css[j] == '{') prof++;
        if (css[j] == '}') {
          prof--;
          if (prof == 0) break;
        }
      }
      i = j + 1;
      continue;
    }
    b.write(css[i]);
    i++;
  }
  return b.toString();
}

_Compuesto? _compuesto(String s) {
  final m = RegExp(
    r'^([a-zA-Z][\w-]*|\*)?((?:\.[\w-]+)*)(#[\w-]+)?((?::[\w-]+)*)$',
  ).firstMatch(s);
  if (m == null) return null;
  final tag = m.group(1);
  return _Compuesto(
    tag == null || tag == '*' ? null : tag.toLowerCase(),
    (m.group(2) ?? '').split('.').where((c) => c.isNotEmpty).toList(),
    m.group(3)?.substring(1),
    (m.group(4) ?? '').split(':').where((c) => c.isNotEmpty).toList(),
  );
}

bool _coincide(dom.Element e, _Compuesto c) {
  if (c.tag != null && e.localName != c.tag) return false;
  if (c.id != null && e.id != c.id) return false;
  if (!c.clases.every(e.classes.contains)) return false;
  for (final p in c.pseudo) {
    final hermanos = e.parent?.children ?? const <dom.Element>[];
    if (p == 'first-child' && (hermanos.isEmpty || hermanos.first != e)) {
      return false;
    }
    if (p == 'last-child' && (hermanos.isEmpty || hermanos.last != e)) {
      return false;
    }
    if (p != 'first-child' && p != 'last-child') return false;
  }
  return true;
}

/// Hoja de estilos acumulada (UA + `<style>` del documento).
class HojaCss {
  final _reglas = <_Regla>[];
  int _orden = 0;

  void agregar(String css, {int base = 0}) {
    for (final m in RegExp(
      r'([^{}]+)\{([^{}]*)\}',
    ).allMatches(_sinAtReglas(css))) {
      final decl = parseDeclaraciones(m.group(2)!);
      if (decl.isEmpty) continue;
      for (final texto in m.group(1)!.split(',')) {
        final partes = texto.trim().split(RegExp(r'\s+'));
        final sel = <_Compuesto>[];
        var ok = texto.trim().isNotEmpty;
        for (final p in partes) {
          final c = _compuesto(p);
          if (c == null) {
            ok = false;
            break;
          }
          sel.add(c);
        }
        if (!ok) continue;
        var esp = base;
        for (final c in sel) {
          esp +=
              (c.id != null ? 100 : 0) +
              (c.clases.length + c.pseudo.length) * 10 +
              (c.tag != null ? 1 : 0);
        }
        _reglas.add(_Regla(sel, esp, _orden++, decl));
      }
    }
  }

  bool _aplica(dom.Element e, _Regla r) {
    if (!_coincide(e, r.sel.last)) return false;
    var i = r.sel.length - 2;
    var p = e.parent;
    while (i >= 0 && p != null) {
      if (_coincide(p, r.sel[i])) i--;
      p = p.parent;
    }
    return i < 0;
  }

  /// Declaraciones que aplican al elemento, en orden de cascada (el `style` en línea gana).
  Map<String, String> para(dom.Element e) {
    final coinciden = _reglas.where((r) => _aplica(e, r)).toList()
      ..sort((a, b) {
        final c = a.esp.compareTo(b.esp);
        return c != 0 ? c : a.orden.compareTo(b.orden);
      });
    final o = <String, String>{};
    for (final r in coinciden) {
      o.addAll(r.decl);
    }
    final enLinea = e.attributes['style'];
    if (enLinea != null) o.addAll(parseDeclaraciones(enLinea));
    return o;
  }
}
