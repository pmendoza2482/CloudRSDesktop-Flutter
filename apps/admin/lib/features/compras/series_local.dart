/// Validaciones locales de series y garantía (`series-local.model.ts`).
String normalizarSerie(String s) => s.replaceAll(RegExp(r'^ +| +$'), '');

String? validarCantidad(
  double cantidad,
  bool serializada, [
  double? pendiente,
]) {
  if (!cantidad.isFinite || cantidad < 0) {
    return 'Ingrese una cantidad válida mayor o igual a cero.';
  }
  if (serializada && cantidad != cantidad.truncateToDouble()) {
    return 'Los artículos con serie requieren cantidades enteras.';
  }
  if (pendiente != null &&
      (!pendiente.isFinite || pendiente < 0 || cantidad > pendiente)) {
    return 'La cantidad a recibir no puede superar la cantidad pendiente.';
  }
  return null;
}

String? validarSeries(List<String> series, double cantidad) {
  final e = validarCantidad(cantidad, true);
  if (e != null) return e;
  final n = series.map(normalizarSerie).toList();
  if (n.any((s) => s.isEmpty || s.length > 100)) {
    return 'Cada serie debe tener entre 1 y 100 caracteres.';
  }
  if (n.toSet().length != n.length) {
    return 'Hay series repetidas dentro de la captura de este artículo.';
  }
  if (series.length != cantidad.toInt()) {
    return 'Se requiere una serie por unidad: ${series.length} de ${cantidad.toInt()} capturadas.';
  }
  return null;
}

/// `validarGarantiaLocal`.
String? validarGarantia({
  required bool requiereSerie,
  int? meses,
  String condiciones = '',
}) {
  final tiene = condiciones.trim().isNotEmpty;
  if (condiciones.length > 2000) {
    return 'Las condiciones no pueden superar 2000 caracteres.';
  }
  if (!requiereSerie && meses == null && !tiene) return null;
  if (meses == null || meses <= 0) {
    return 'Indique una duración de garantía entera y positiva.';
  }
  if (!tiene) return 'Indique las condiciones de garantía.';
  return null;
}
