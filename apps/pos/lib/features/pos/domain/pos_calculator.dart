import 'package:cloudrs_core/utils/money.dart';
import 'cart_line.dart';

/// Cálculo de líneas y totales del POS.
///
/// Portado literalmente de `recalcularDetalle` y los getters `*POS` de
/// `pos.component.ts`. IMPORTANTE (AGENTS.md del proyecto web): los montos
/// UNITARIOS se redondean a 2 decimales ANTES de multiplicar por la cantidad.
/// No "mejorar" este orden: el backend valida los totales contra él.
abstract final class PosCalculator {
  static void recalcularLinea(
    CartLine d, {
    required double impuestoPorcentaje,
    required bool impuestoIncluidoEnPrecio,
    required bool modoDevolucion,
  }) {
    final precio = d.precio.abs();
    final cantidadRaw = d.cantidad == 0 ? 1.0 : d.cantidad;
    final signo = (cantidadRaw < 0 || modoDevolucion) ? -1 : 1;
    final cantidad = signo * _max(0.01, cantidadRaw.abs());
    final tasa = _max(0, impuestoPorcentaje) / 100;

    double subtotalU, impuestoU, totalU;
    if (impuestoIncluidoEnPrecio && tasa > 0) {
      totalU = precio;
      subtotalU = precio / (1 + tasa);
      impuestoU = totalU - subtotalU;
    } else {
      subtotalU = precio;
      impuestoU = tasa > 0 ? precio * tasa : 0;
      totalU = subtotalU + impuestoU;
    }

    d.subtotalUnitario = round2(subtotalU);
    d.impuestoUnitario = round2(impuestoU);
    d.totalUnitario = round2(totalU);
    d.subtotal = round2(d.subtotalUnitario * cantidad);
    d.total = round2(d.totalUnitario * cantidad);
    d.cantidad = cantidad;
  }

  static double _max(double a, double b) => a > b ? a : b;

  static double subtotal(Iterable<CartLine> l) =>
      l.fold(0.0, (a, d) => a + d.subtotal);

  /// Impuesto del documento = total - subtotal (puede diferir del impuesto por línea).
  static double impuesto(Iterable<CartLine> l) =>
      l.fold(0.0, (a, d) => a + (d.total - d.subtotal));

  static double total(Iterable<CartLine> l) => l.fold(0.0, (a, d) => a + d.total);

  /// Ahorro por ofertas; negativo en modo devolución.
  static double ahorro(Iterable<CartLine> l, {required bool modoDevolucion}) {
    final t = l.fold(0.0, (a, d) {
      final completo = (d.precioCompleto == 0 ? d.precio : d.precioCompleto).abs();
      final dif = completo - d.precio.abs();
      return a + (dif > 0 ? dif : 0) * d.cantidad.abs();
    });
    return round2(modoDevolucion ? -t.abs() : t);
  }
}
