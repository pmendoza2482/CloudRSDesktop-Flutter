import 'package:cloudrs_core/utils/money.dart';
import '../data/cotizacion_models.dart';
import '../data/pos_models.dart';
import 'cart_line.dart';
import 'pos_calculator.dart';

/// Datos necesarios para armar el cuerpo de `POST Transaccion/GuardarVenta`.
class DatosVenta {
  const DatosVenta({
    required this.lineas,
    required this.formasPago,
    required this.loteId,
    required this.usuarioId,
    required this.login,
    this.cliente,
    this.modoDevolucion = false,
    this.idRecuperacion,
    this.comentarios = '',
    this.referencia = '',
    this.formaPagoCambioId,
    this.formaPagoCredito,
    this.cotizacion,
  });

  final List<CartLine> lineas;
  final List<FormaPagoPos> formasPago;
  final int loteId;
  final int usuarioId;
  final String login;
  final Cliente? cliente;
  final bool modoDevolucion;
  final int? idRecuperacion;
  final String comentarios;
  final String referencia;

  /// `formaPagoIdCambioPorDefecto` de la configuración.
  final int? formaPagoCambioId;

  /// No nulo = venta a crédito (el medio con `esCredito` del catálogo).
  final FormaPagoPos? formaPagoCredito;

  /// No nulo = el carrito coincide con esta cotización y la venta la convierte (`cotizacionId`).
  final Cotizacion? cotizacion;

  bool get esCredito => formaPagoCredito != null;
}

/// Arma el cuerpo de la venta ordinaria. Portado campo por campo de `aceptarCobro`
/// (pos.component.ts). Los 5 bloques deben coincidir con lo que valida el backend.
/// Con [DatosVenta.cotizacion] la venta convierte la cotización: cliente y totales salen del documento.
abstract final class VentaBuilder {
  static double _negativo(double v) => v == 0 ? 0 : -v.abs();

  static double totalCobrado(List<FormaPagoPos> fps) =>
      round2(fps.fold(0.0, (a, fp) => a + fp.total));

  static Map<String, dynamic> construir(DatosVenta d) {
    final subtotal = PosCalculator.subtotal(d.lineas);
    final impuesto = PosCalculator.impuesto(d.lineas);
    final total = PosCalculator.total(d.lineas);
    final cobrado = totalCobrado(d.formasPago);
    final cambio = round2(cobrado - total);
    final cambioDisplay = cambio.abs();
    final clienteId = d.cliente?.id;

    final credito = d.esCredito;
    final transaccion = {
      'total': credito ? round2(total) : total,
      'totalImpuestos': credito ? round2(impuesto) : impuesto,
      'comentarios': d.comentarios,
      'referencia': d.referencia,
      'clienteId': clienteId,
      'nombreCliente': d.cliente?.nombreCompleto ?? '',
      'loteId': d.loteId,
      'usuarioId': d.usuarioId,
      'modificadoPor': d.login,
      'idRecuperacion': credito ? null : d.idRecuperacion,
      'ordenOnlineId': null,
    };

    final detalle = d.lineas.map((l) => {
          'descripcion': l.descripcion,
          'tieneImpuesto': l.impuestoId > 0,
          'costo': l.costo,
          'precioCompleto': l.precioCompleto,
          'precio': l.precio,
          'impuestoSobreVentas': round2(l.impuestoUnitario * l.cantidad),
          'cantidad': l.cantidad,
          'comision': l.comision,
          'comentarios': '',
          'articuloId': l.articuloId,
          'articuloSerieIds': l.requiereSerie ? l.series.map((s) => s.articuloSerieId).toList() : <int>[],
          'vendedorId': l.vendedorId,
          'modificadoPor': d.login,
        }).toList();

    final pagos = <Map<String, dynamic>>[];
    for (final fp in credito ? const <FormaPagoPos>[] : d.formasPago) {
      if (fp.total > 0) {
        pagos.add({
          'loteId': d.loteId,
          'formaPagoId': fp.id,
          'descripcion': fp.descripcion,
          'total': round2(fp.total),
        });
      }
    }
    final cambioId = d.formaPagoCambioId ?? 0;
    if (!credito && cambio > 0 && cambioId > 0) {
      final fpCambio = d.formasPago.where((f) => f.id == cambioId).firstOrNull;
      pagos.add({
        'loteId': d.loteId,
        'formaPagoId': fpCambio?.id ?? cambioId,
        'descripcion': fpCambio?.descripcion ?? '',
        'total': round2(-cambio),
      });
    }

    final porImpuesto = <int, double>{};
    for (final l in d.lineas) {
      if (l.impuestoId == 0) continue;
      final imp = round2(l.impuestoUnitario * l.cantidad);
      porImpuesto[l.impuestoId] = round2((porImpuesto[l.impuestoId] ?? 0) + imp);
    }
    final impuestoTotal = porImpuesto.entries
        .map((e) => {'loteId': d.loteId, 'impuestoId': e.key, 'total': e.value})
        .toList();

    final esRecuperacion = d.idRecuperacion != null;
    final lotePos = <String, dynamic>{
      'id': d.loteId,
      'venta': esRecuperacion ? 0 : round2(subtotal),
      'devolucion': esRecuperacion ? round2(subtotal) : 0,
      'impuesto': round2(impuesto),
      'ventasMasImpuestos': d.modoDevolucion ? 0 : round2(total),
      'conteoClientes': clienteId == null ? 0 : 1,
      'totalCobrado': d.modoDevolucion ? _negativo(round2(total)) : cobrado,
      'totalCambio': d.modoDevolucion ? 0 : round2(-cambioDisplay),
      'descuento': PosCalculator.ahorro(d.lineas, modoDevolucion: d.modoDevolucion),
      'costo': round2(d.lineas.fold(0.0, (a, l) {
        final c = l.costo.abs() * l.cantidad.abs();
        return a + (d.modoDevolucion ? -c : c);
      })),
    };

    final cot = d.cotizacion;
    if (cot != null) {
      transaccion['clienteId'] = cot.clienteId;
      transaccion['nombreCliente'] = cot.nombreCliente;
      transaccion['total'] = cot.total;
      transaccion['totalImpuestos'] = cot.impuestos;
      lotePos['conteoClientes'] = cot.clienteId == null ? 0 : 1;
    }

    if (credito) {
      final t = round2(transaccion['total'] as num);
      final imp = round2(transaccion['totalImpuestos'] as num);
      transaccion['total'] = t;
      transaccion['totalImpuestos'] = imp;
      lotePos['venta'] = round2(t - imp);
      lotePos['devolucion'] = 0;
      lotePos['impuesto'] = imp;
      lotePos['ventasMasImpuestos'] = t;
      lotePos['totalCobrado'] = t;
      lotePos['totalCambio'] = 0;
      pagos.add({
        'loteId': d.loteId,
        'formaPagoId': d.formaPagoCredito!.id,
        'descripcion': d.formaPagoCredito!.descripcion,
        'total': t,
      });
    }

    return {
      if (cot != null) 'cotizacionId': cot.id,
      'transaccion': transaccion,
      'transaccionDetalle': detalle,
      'formaPagoIngreso': pagos,
      'impuestoTotal': impuestoTotal,
      'lotePos': lotePos,
    };
  }
}
