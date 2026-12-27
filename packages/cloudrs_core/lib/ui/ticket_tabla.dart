import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'ticket_css.dart';

class _CeldaDatos extends ContainerBoxParentData<RenderBox> {
  int fila = 0, col = 0, span = 1;
  Dim ancho = const Dim.auto();
}

/// Datos de posición de una celda (`<td>`/`<th>`) dentro de la tabla.
class CeldaTabla extends ParentDataWidget<_CeldaDatos> {
  const CeldaTabla({
    super.key,
    required this.fila,
    required this.col,
    required this.span,
    required this.ancho,
    required super.child,
  });
  final int fila, col, span;
  final Dim ancho;

  @override
  void applyParentData(RenderObject renderObject) {
    final d = renderObject.parentData! as _CeldaDatos;
    var cambio = false;
    if (d.fila != fila || d.col != col || d.span != span) {
      d.fila = fila;
      d.col = col;
      d.span = span;
      cambio = true;
    }
    d.ancho = ancho;
    if (cambio) renderObject.parent?.markNeedsLayout();
  }

  @override
  Type get debugTypicalAncestorWidgetClass => TablaCss;
}

/// Tabla con el algoritmo de columnas automáticas/fijas de CSS: `colspan`, anchos en px/%/calc,
/// `table-layout: fixed`, `border-spacing`. Las celdas se alinean arriba (`vertical-align: top`).
class TablaCss extends MultiChildRenderObjectWidget {
  const TablaCss({
    super.key,
    required this.ancho,
    required this.fija,
    required this.espacio,
    required super.children,
  });
  final Dim ancho;
  final bool fija;
  final double espacio;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderTablaCss(ancho, fija, espacio);

  @override
  void updateRenderObject(BuildContext context, RenderTablaCss r) {
    r
      ..ancho = ancho
      ..fija = fija
      ..espacio = espacio;
  }
}

class RenderTablaCss extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _CeldaDatos>,
        RenderBoxContainerDefaultsMixin<RenderBox, _CeldaDatos> {
  RenderTablaCss(this._ancho, this._fija, this._espacio);

  Dim _ancho;
  bool _fija;
  double _espacio;

  set ancho(Dim v) {
    if (v == _ancho) return;
    _ancho = v;
    markNeedsLayout();
  }

  set fija(bool v) {
    if (v == _fija) return;
    _fija = v;
    markNeedsLayout();
  }

  set espacio(double v) {
    if (v == _espacio) return;
    _espacio = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _CeldaDatos) child.parentData = _CeldaDatos();
  }

  Iterable<(RenderBox, _CeldaDatos)> get _celdas sync* {
    var c = firstChild;
    while (c != null) {
      final d = c.parentData! as _CeldaDatos;
      yield (c, d);
      c = d.nextSibling;
    }
  }

  /// Anchos de columna para el ancho disponible [avail] (infinito = contenido máximo).
  List<double> _columnas(double avail) {
    var n = 0;
    for (final (_, d) in _celdas) {
      n = math.max(n, d.col + d.span);
    }
    if (n == 0) return const [];
    final maxW = List<double>.filled(n, 0);
    final minW = List<double>.filled(n, 0);
    final fijo = List<double?>.filled(n, null);
    final acotado = avail.isFinite;
    final ancho = acotado ? _ancho.resolver(avail) : null;
    final base = ancho ?? avail;

    for (final (c, d) in _celdas) {
      if (d.span != 1) continue;
      maxW[d.col] = math.max(
        maxW[d.col],
        c.getMaxIntrinsicWidth(double.infinity),
      );
      minW[d.col] = math.max(
        minW[d.col],
        c.getMinIntrinsicWidth(double.infinity),
      );
      final f = acotado || d.ancho.px != null ? d.ancho.resolver(base) : null;
      if (f != null) fijo[d.col] = math.max(fijo[d.col] ?? 0, f);
    }
    for (final (c, d) in _celdas) {
      if (d.span == 1) continue;
      final extra = _espacio * (d.span - 1);
      for (final (lista, medida) in [
        (maxW, c.getMaxIntrinsicWidth(double.infinity)),
        (minW, c.getMinIntrinsicWidth(double.infinity)),
      ]) {
        var tengo = extra;
        for (var i = d.col; i < d.col + d.span; i++) {
          tengo += lista[i];
        }
        if (medida > tengo) {
          final suma = (medida - tengo) / d.span;
          for (var i = d.col; i < d.col + d.span; i++) {
            lista[i] += suma;
          }
        }
      }
    }

    final w = List<double>.filled(n, 0);
    var sumaFijos = 0.0;
    final libres = <int>[];
    for (var i = 0; i < n; i++) {
      final f = fijo[i];
      if (f != null) {
        w[i] = f;
        sumaFijos += f;
      } else {
        libres.add(i);
      }
    }
    final contenido = acotado
        ? (ancho ?? avail) - _espacio * (n + 1)
        : double.infinity;
    final resto = contenido - sumaFijos;

    if (_fija && ancho != null && libres.isNotEmpty) {
      for (final i in libres) {
        w[i] = math.max(0, resto) / libres.length;
      }
      return w;
    }

    var deseado = 0.0;
    for (final i in libres) {
      deseado += maxW[i];
    }
    if (!acotado || deseado + sumaFijos <= contenido) {
      if (ancho != null && acotado && libres.isNotEmpty && deseado < resto) {
        // Ancho explícito: el sobrante se reparte en proporción al contenido.
        for (final i in libres) {
          w[i] = deseado > 0
              ? maxW[i] + (resto - deseado) * maxW[i] / deseado
              : resto / libres.length;
        }
      } else {
        for (final i in libres) {
          w[i] = maxW[i];
        }
      }
    } else if (libres.isNotEmpty) {
      final k = math.max(0, resto) / deseado;
      for (final i in libres) {
        w[i] = math.max(math.min(minW[i], maxW[i]), maxW[i] * k);
      }
    }
    return w;
  }

  double _anchoTabla(List<double> w, double avail) {
    final suma = w.fold<double>(0, (a, b) => a + b) + _espacio * (w.length + 1);
    final fijo = avail.isFinite ? _ancho.resolver(avail) : null;
    return fijo ?? suma;
  }

  @override
  double computeMaxIntrinsicWidth(double height) {
    final w = _columnas(double.infinity);
    return w.fold<double>(0, (a, b) => a + b) + _espacio * (w.length + 1);
  }

  @override
  double computeMinIntrinsicWidth(double height) {
    var n = 0;
    for (final (_, d) in _celdas) {
      n = math.max(n, d.col + d.span);
    }
    final mins = List<double>.filled(n, 0);
    for (final (c, d) in _celdas) {
      if (d.span != 1) continue;
      mins[d.col] = math.max(
        mins[d.col],
        c.getMinIntrinsicWidth(double.infinity),
      );
    }
    return mins.fold<double>(0, (a, b) => a + b) + _espacio * (n + 1);
  }

  @override
  double computeMinIntrinsicHeight(double width) => 0;
  @override
  double computeMaxIntrinsicHeight(double width) => 0;

  @override
  void performLayout() {
    final avail = constraints.maxWidth;
    final w = _columnas(avail);
    final x = List<double>.filled(w.length, 0);
    var acc = _espacio;
    for (var i = 0; i < w.length; i++) {
      x[i] = acc;
      acc += w[i] + _espacio;
    }
    final filas = <int, double>{};
    for (final (c, d) in _celdas) {
      var ancho = _espacio * (d.span - 1);
      for (var i = d.col; i < d.col + d.span; i++) {
        ancho += w[i];
      }
      c.layout(BoxConstraints.tightFor(width: ancho), parentUsesSize: true);
      if (d.span == 1 || true) {
        filas[d.fila] = math.max(filas[d.fila] ?? 0, c.size.height);
      }
    }
    final y = <int, double>{};
    var ay = _espacio;
    final orden = filas.keys.toList()..sort();
    for (final f in orden) {
      y[f] = ay;
      ay += filas[f]! + _espacio;
    }
    for (final (c, d) in _celdas) {
      (c.parentData! as _CeldaDatos).offset = Offset(x[d.col], y[d.fila] ?? 0);
    }
    final alto = orden.isEmpty ? 0.0 : ay;
    size = constraints.constrain(Size(_anchoTabla(w, avail), alto));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// Caja con ancho CSS (px, %, calc) y márgenes horizontales; a diferencia de `LayoutBuilder`
/// soporta dimensiones intrínsecas (necesario dentro de celdas de tabla).
class AnchoCss extends SingleChildRenderObjectWidget {
  const AnchoCss({
    super.key,
    required this.ancho,
    required this.extra,
    required this.ml,
    required this.mr,
    required this.centrado,
    required this.encoger,
    required super.child,
  });

  /// Ancho CSS del contenido (`auto` = llena el contenedor).
  final Dim ancho;

  /// Relleno+borde horizontal que se suma al ancho (modelo `content-box`).
  final double extra;
  final double ml, mr;
  final bool centrado, encoger;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderAnchoCss(ancho, extra, ml, mr, centrado, encoger);

  @override
  void updateRenderObject(BuildContext context, RenderAnchoCss r) {
    r
      ..ancho = ancho
      ..extra = extra
      ..ml = ml
      ..mr = mr
      ..centrado = centrado
      ..encoger = encoger;
  }
}

class RenderAnchoCss extends RenderShiftedBox {
  RenderAnchoCss(
    this._ancho,
    this._extra,
    this._ml,
    this._mr,
    this._centrado,
    this._encoger,
  ) : super(null);

  Dim _ancho;
  double _extra, _ml, _mr;
  bool _centrado, _encoger;

  set ancho(Dim v) {
    _ancho = v;
    markNeedsLayout();
  }

  set extra(double v) {
    _extra = v;
    markNeedsLayout();
  }

  set ml(double v) {
    _ml = v;
    markNeedsLayout();
  }

  set mr(double v) {
    _mr = v;
    markNeedsLayout();
  }

  set centrado(bool v) {
    _centrado = v;
    markNeedsLayout();
  }

  set encoger(bool v) {
    _encoger = v;
    markNeedsLayout();
  }

  @override
  double computeMaxIntrinsicWidth(double height) {
    final c = child?.getMaxIntrinsicWidth(height) ?? 0;
    return (_ancho.px != null ? _ancho.px! + _extra : c) + _ml + _mr;
  }

  @override
  double computeMinIntrinsicWidth(double height) {
    final c = child?.getMinIntrinsicWidth(height) ?? 0;
    return (_ancho.px != null ? _ancho.px! + _extra : c) + _ml + _mr;
  }

  @override
  double computeMinIntrinsicHeight(double width) =>
      child?.getMinIntrinsicHeight(math.max(0, width - _ml - _mr)) ?? 0;
  @override
  double computeMaxIntrinsicHeight(double width) =>
      child?.getMaxIntrinsicHeight(math.max(0, width - _ml - _mr)) ?? 0;

  @override
  void performLayout() {
    final c = constraints;
    final tope = c.maxWidth.isFinite ? c.maxWidth : null;
    final h = child;
    if (h == null) {
      size = c.constrain(Size.zero);
      return;
    }
    final disponible = tope == null ? double.infinity : tope - _ml - _mr;
    double w;
    BoxConstraints cc;
    if (!_ancho.esAuto && tope != null) {
      w = math.min(
        math.max(0, (_ancho.resolver(tope) ?? tope) + _extra),
        tope - (_centrado ? 0 : _ml),
      );
      cc = BoxConstraints.tightFor(width: w);
    } else if (_encoger) {
      cc = BoxConstraints(maxWidth: math.max(0, disponible));
      w = 0;
    } else {
      cc = BoxConstraints(
        minWidth: tope == null ? 0 : math.max(0, c.minWidth - _ml - _mr),
        maxWidth: math.max(0, disponible),
      );
      w = 0;
    }
    h.layout(cc, parentUsesSize: true);
    final ancho = tope ?? (h.size.width + _ml + _mr);
    final dx = (_centrado && (!_ancho.esAuto || _encoger))
        ? (ancho - h.size.width) / 2
        : _ml;
    (h.parentData! as BoxParentData).offset = Offset(dx, 0);
    size = c.constrain(Size(ancho, h.size.height));
  }
}
