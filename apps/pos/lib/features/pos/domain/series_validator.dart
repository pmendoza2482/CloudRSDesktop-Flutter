import 'cart_line.dart';

/// Validación de series antes de cobrar (`errorVentaSeries` del POS web).
/// Devuelve null si todo está bien o el mensaje para el usuario.
String? errorVentaSeries(List<CartLine> lineas, {required bool modoDevolucion}) {
  if (modoDevolucion && lineas.any((d) => d.requiereSerie)) {
    return 'No se pueden mezclar devoluciones con ventas serializadas.';
  }
  final seleccionadas = <int>[];
  for (final d in lineas) {
    if (!d.requiereSerie) continue;
    final cantidad = d.cantidad;
    if (cantidad <= 0 || cantidad != cantidad.truncateToDouble()) {
      return 'Los artículos serializados requieren cantidades enteras positivas.';
    }
    final n = cantidad.toInt();
    if (d.series.length != n) {
      return 'Capture una serie por unidad de "${d.descripcion}" (${d.series.length} de $n).';
    }
    if (d.series.any((s) => s.invalidada)) {
      return 'Revise las unidades con serie de "${d.descripcion}".';
    }
    seleccionadas.addAll(d.series.map((s) => s.articuloSerieId));
  }
  if (seleccionadas.length > 1000) return 'La factura no puede contener más de 1000 series.';
  if (seleccionadas.toSet().length != seleccionadas.length) {
    return 'No se puede repetir una serie entre líneas del carrito.';
  }
  return null;
}
