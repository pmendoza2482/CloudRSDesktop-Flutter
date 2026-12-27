import 'package:cloudrs_core/utils/money.dart';
import '../data/cotizacion_models.dart';
import '../data/pos_models.dart';
import 'cart_line.dart';

bool _igual(double a, double b) => a.isFinite && b.isFinite && (a - b).abs() < 0.0049;

/// `validarFiscalCotizacion` (cotizacion-pos.adapter.ts): una cotización solo se cobra en el POS si
/// sus importes históricos son coherentes con el cálculo fiscal del POS. Devuelve los conflictos.
List<String> validarFiscalCotizacion(Cotizacion c) {
  final conflictos = <String>[];
  final impuestos = <int, double>{};
  final lineas = [...c.detalles]..sort((a, b) => a.renglon.compareTo(b.renglon));
  for (final l in lineas) {
    final p = l.calculoPos;
    if (p == null ||
        ![p.subtotalUnitario, p.impuestoUnitario, p.totalUnitario, p.impuestoSobreVentas]
            .every((n) => n.isFinite && n >= 0)) {
      conflictos.add('Renglón ${l.renglon}: cotización incompatible; faltan datos fiscales POS válidos (calculoPos).');
      continue;
    }
    if (!l.cantidad.isFinite ||
        l.cantidad <= 0 ||
        ![l.precio, l.precioCompleto, l.subtotal, l.total, l.impuesto, l.descuento].every((n) => n.isFinite && n >= 0) ||
        l.precioCompleto < l.precio ||
        !_igual(round2(p.subtotalUnitario * l.cantidad), l.subtotal) ||
        !_igual(round2(p.totalUnitario * l.cantidad), l.total) ||
        !_igual(round2(p.impuestoUnitario * l.cantidad), p.impuestoSobreVentas) ||
        !_igual(round2(l.total - l.subtotal), l.impuesto)) {
      conflictos.add('Renglón ${l.renglon}: el cálculo fiscal/redondeo POS no coincide con los importes históricos.');
    }
    final id = l.impuestoId;
    if (id != null && id != 0) {
      impuestos[id] = round2((impuestos[id] ?? 0) + p.impuestoSobreVentas);
    }
  }

  final totales = c.impuestoTotalPos;
  if (totales == null) {
    conflictos.add('Cotización incompatible: falta el desglose fiscal de venta (impuestoTotalPos).');
  } else if (totales.length != impuestos.length ||
      totales.map((i) => i.impuestoId).toSet().length != impuestos.length ||
      totales.any((i) => !impuestos.containsKey(i.impuestoId) || !_igual(i.total, impuestos[i.impuestoId]!))) {
    conflictos.add('El desglose impuestoTotalPos no coincide con los impuestos de detalle de venta.');
  }

  double suma(double Function(CotizacionDetalle) f) => c.detalles.fold(0.0, (a, l) => a + f(l));
  if (!_igual(round2(suma((l) => l.subtotal)), c.subtotal) ||
      !_igual(round2(suma((l) => l.total)), c.total) ||
      !_igual(round2(suma((l) => l.impuesto)), c.impuestos) ||
      !_igual(round2(c.subtotal + c.impuestos), c.total) ||
      !_igual(
          round2(suma((l) => (l.precioCompleto - l.precio > 0 ? l.precioCompleto - l.precio : 0) * l.cantidad)),
          c.descuento)) {
    conflictos.add('Los totales históricos de la cotización no coinciden con sus renglones.');
  }
  return conflictos;
}

/// Resultado de adaptar una cotización al carrito del POS.
class CotizacionAdaptada {
  CotizacionAdaptada(this.lineas, this.conflictos);
  final List<CartLine> lineas;
  final List<String> conflictos;
}

/// `adaptarCotizacionPos`: arma las líneas del carrito con los importes HISTÓRICOS de la cotización
/// (no se recalculan) y el costo operativo actual de cada artículo.
CotizacionAdaptada adaptarCotizacionPos(CotizacionRecuperada revision, Map<int, ArticuloPos> articulos) {
  final conflictos = validarFiscalCotizacion(revision.cotizacion);
  final lineas = <CartLine>[];
  for (final l in revision.cotizacion.detalles) {
    final a = articulos[l.articuloId];
    final disp = revision.disponibilidad
        .where((d) => d.renglon == l.renglon && d.articuloId == l.articuloId)
        .firstOrNull;
    if (a == null || a.costo == null || !a.costo!.isFinite) {
      conflictos.add('Renglón ${l.renglon}: no se obtuvo el costo operativo actual.');
    }
    if (disp == null) conflictos.add('Renglón ${l.renglon}: falta disponibilidad.');
    final linea = CartLine(
      articuloId: l.articuloId,
      codigo: l.codigo,
      descripcion: l.descripcion,
      precio: l.precio,
      precioCompleto: l.precioCompleto,
      impuestoId: l.impuestoId ?? 0,
      cantidad: l.cantidad,
      enOferta: l.precio < l.precioCompleto,
      costo: a?.costo ?? 0,
      existencia: disp?.cantidadDisponible ?? 0,
      requiereSerie: disp?.requiereSerie ?? a?.requiereSerie ?? false,
      precioLimiteInferior: a?.precioLimiteInferior,
      precioA: a?.precioA,
      precioB: a?.precioB,
      precioC: a?.precioC,
      precioOferta: a?.precioOferta,
    );
    final p = l.calculoPos;
    linea
      ..subtotalUnitario = p?.subtotalUnitario ?? double.nan
      ..impuestoUnitario = p?.impuestoUnitario ?? double.nan
      ..totalUnitario = p?.totalUnitario ?? double.nan
      ..subtotal = l.subtotal
      ..total = l.total;
    lineas.add(linea);
  }
  return CotizacionAdaptada(lineas, conflictos);
}

/// `cotizacionCarritoCoincide`: el carrito sigue siendo, línea a línea, la cotización cargada.
/// Si el usuario lo edita o fija otro cliente, la venta se registra como ordinaria (sin `cotizacionId`).
bool cotizacionCarritoCoincide(
  CotizacionRecuperada r,
  List<CartLine> carrito, {
  required double totalCarrito,
  required double impuestoCarrito,
  int? clienteManualId,
}) {
  final c = r.cotizacion;
  final lineas = [...c.detalles]..sort((a, b) => a.renglon.compareTo(b.renglon));
  if (lineas.length != carrito.length) return false;
  for (var i = 0; i < lineas.length; i++) {
    final l = lineas[i], d = carrito[i], p = l.calculoPos;
    if (p == null) return false;
    final ok = d.articuloId == l.articuloId &&
        d.cantidad == l.cantidad &&
        d.precio == l.precio &&
        d.precioCompleto == l.precioCompleto &&
        d.impuestoId == (l.impuestoId ?? 0) &&
        _igual(d.subtotalUnitario, p.subtotalUnitario) &&
        _igual(d.impuestoUnitario, p.impuestoUnitario) &&
        _igual(d.totalUnitario, p.totalUnitario) &&
        _igual(d.subtotal, l.subtotal) &&
        _igual(d.total, l.total) &&
        _igual(round2(d.subtotalUnitario * d.cantidad), l.subtotal) &&
        _igual(round2(d.totalUnitario * d.cantidad), l.total) &&
        _igual(round2(d.impuestoUnitario * d.cantidad), p.impuestoSobreVentas) &&
        d.costo.isFinite;
    if (!ok) return false;
  }
  final clienteDiverge = clienteManualId != null && clienteManualId > 0 && clienteManualId != c.clienteId;
  return !clienteDiverge && _igual(totalCarrito, c.total) && _igual(impuestoCarrito, c.impuestos);
}
