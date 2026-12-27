import 'dart:math' as math;

import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:flutter/material.dart';

import 'ventas_models.dart';

/// Venta neta por día: periodo actual (línea sólida) vs anterior (punteada).
/// Misma geometría que el SVG de la web (560×150, margen 10).
class GraficoTendencia extends StatelessWidget {
  const GraficoTendencia({
    super.key,
    required this.actual,
    required this.anterior,
  });
  final List<PuntoVentas> actual, anterior;

  static const ancho = 560.0, alto = 150.0;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: ancho / alto,
      child: CustomPaint(painter: _Pintor(actual, anterior)),
    );
  }
}

class _Pintor extends CustomPainter {
  _Pintor(this.actual, this.anterior);
  final List<PuntoVentas> actual, anterior;
  static const pad = 10.0;

  List<Offset> _puntos(
    List<PuntoVentas> serie,
    int total,
    double min,
    double max,
    Size s,
  ) {
    final w = s.width - pad * 2, h = s.height - pad * 2;
    return [
      for (var i = 0; i < serie.length; i++)
        Offset(
          pad + (total <= 1 ? 0 : (i / (total - 1)) * w),
          pad + h - ((serie[i].ventaNeta - min) / (max - min)) * h,
        ),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final valores = [...actual, ...anterior].map((p) => p.ventaNeta);
    final max0 = valores.fold<double>(0, math.max);
    final min = valores.fold<double>(0, math.min);
    final max = max0 == min ? min + 1 : max0;

    final ant = _puntos(anterior, actual.length, min, max, size);
    final act = _puntos(actual, actual.length, min, max, size);

    if (ant.length >= 2) {
      final p = Paint()
        ..color = Tk.borde
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke;
      // Punteada 5-4
      for (var i = 0; i < ant.length - 1; i++) {
        _linea(canvas, ant[i], ant[i + 1], p);
      }
    }
    if (act.length >= 2) {
      final path = Path()..moveTo(act.first.dx, act.first.dy);
      for (final o in act.skip(1)) {
        path.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = Tk.primario
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  void _linea(Canvas canvas, Offset a, Offset b, Paint p) {
    final d = (b - a).distance;
    if (d == 0) return;
    final dir = (b - a) / d;
    var t = 0.0;
    while (t < d) {
      final fin = math.min(t + 5, d);
      canvas.drawLine(a + dir * t, a + dir * fin, p);
      t += 9;
    }
  }

  @override
  bool shouldRepaint(_Pintor old) =>
      old.actual != actual || old.anterior != anterior;
}
