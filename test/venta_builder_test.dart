import 'package:cloudrsdesktop/features/pos/data/pos_models.dart';
import 'package:cloudrsdesktop/features/pos/domain/cart_line.dart';
import 'package:cloudrsdesktop/features/pos/domain/pos_calculator.dart';
import 'package:cloudrsdesktop/features/pos/domain/series_validator.dart';
import 'package:cloudrsdesktop/features/pos/domain/venta_builder.dart';
import 'package:flutter_test/flutter_test.dart';

CartLine linea({
  int id = 1,
  double precio = 100,
  double cantidad = 1,
  double? completo,
  int impuestoId = 1,
  bool serie = false,
}) {
  final l = CartLine(
    articuloId: id,
    codigo: 'A$id',
    descripcion: 'Artículo $id',
    precio: precio,
    precioCompleto: completo ?? precio,
    impuestoId: impuestoId,
    cantidad: cantidad,
    costo: 60,
    requiereSerie: serie,
  );
  PosCalculator.recalcularLinea(l,
      impuestoPorcentaje: impuestoId == 0 ? 0 : 15, impuestoIncluidoEnPrecio: false, modoDevolucion: false);
  return l;
}

DatosVenta datos(List<CartLine> ls, List<FormaPagoPos> fps, {Cliente? cliente, int? cambioId}) => DatosVenta(
      lineas: ls,
      formasPago: fps,
      loteId: 7,
      usuarioId: 5,
      login: 'cajero',
      cliente: cliente,
      formaPagoCambioId: cambioId,
    );

void main() {
  group('VentaBuilder.construir', () {
    test('venta en efectivo con cambio', () {
      final ls = [linea(precio: 100, cantidad: 2)]; // total 230
      final efectivo = FormaPagoPos(id: 1, descripcion: 'Efectivo', total: 500);
      final tarjeta = FormaPagoPos(id: 2, descripcion: 'Tarjeta');
      final b = VentaBuilder.construir(datos(ls, [efectivo, tarjeta], cambioId: 1));

      final t = b['transaccion'] as Map;
      expect(t['total'], 230);
      expect(t['totalImpuestos'], 30);
      expect(t['loteId'], 7);
      expect(t['usuarioId'], 5);
      expect(t['modificadoPor'], 'cajero');
      expect(t['idRecuperacion'], isNull);
      expect(t['ordenOnlineId'], isNull);
      expect(t['clienteId'], isNull);
      expect(t['nombreCliente'], '');

      final pagos = b['formaPagoIngreso'] as List;
      expect(pagos.length, 2); // efectivo + línea de cambio; tarjeta en 0 se omite
      expect(pagos[0], {'loteId': 7, 'formaPagoId': 1, 'descripcion': 'Efectivo', 'total': 500});
      expect(pagos[1]['total'], -270);
      expect(pagos[1]['formaPagoId'], 1);

      final lote = b['lotePos'] as Map;
      expect(lote['id'], 7);
      expect(lote['venta'], 200);
      expect(lote['devolucion'], 0);
      expect(lote['impuesto'], 30);
      expect(lote['ventasMasImpuestos'], 230);
      expect(lote['conteoClientes'], 0);
      expect(lote['totalCobrado'], 500);
      expect(lote['totalCambio'], -270);
      expect(lote['costo'], 120);
      expect(lote['descuento'], 0);

      expect(b['impuestoTotal'], [
        {'loteId': 7, 'impuestoId': 1, 'total': 30}
      ]);
    });

    test('sin forma de pago de cambio configurada no agrega la línea de cambio', () {
      final b = VentaBuilder.construir(datos(
          [linea()], [FormaPagoPos(id: 1, descripcion: 'Efectivo', total: 200)]));
      expect((b['formaPagoIngreso'] as List).length, 1);
    });

    test('pago exacto: sin cambio', () {
      final b = VentaBuilder.construir(
          datos([linea()], [FormaPagoPos(id: 1, descripcion: 'Efectivo', total: 115)], cambioId: 1));
      expect((b['formaPagoIngreso'] as List).length, 1);
      expect((b['lotePos'] as Map)['totalCambio'], 0);
    });

    test('cliente fijado cuenta como 1 y viaja en la transacción', () {
      final c = const Cliente(id: 9, numeroCuenta: 'C-9', nombres: 'Ana', apellidos: 'Pérez');
      final b = VentaBuilder.construir(
          datos([linea()], [FormaPagoPos(id: 1, descripcion: 'E', total: 115)], cliente: c));
      expect((b['transaccion'] as Map)['clienteId'], 9);
      expect((b['transaccion'] as Map)['nombreCliente'], 'Ana Pérez');
      expect((b['lotePos'] as Map)['conteoClientes'], 1);
    });

    test('detalle: impuesto de la línea y series solo si requiere serie', () {
      final a = linea(id: 1, precio: 100, cantidad: 2);
      final b = linea(id: 2, precio: 10, serie: true, impuestoId: 0)
        ..series = [SerieDisponible(articuloSerieId: 77, numeroSerie: 'SN1')];
      final r = VentaBuilder.construir(datos([a, b], [FormaPagoPos(id: 1, descripcion: 'E', total: 500)]));
      final det = r['transaccionDetalle'] as List;
      expect(det[0]['impuestoSobreVentas'], 30);
      expect(det[0]['tieneImpuesto'], isTrue);
      expect(det[0]['articuloSerieIds'], isEmpty);
      expect(det[1]['tieneImpuesto'], isFalse);
      expect(det[1]['articuloSerieIds'], [77]);
      // solo la línea con impuesto aparece en impuestoTotal
      expect((r['impuestoTotal'] as List).length, 1);
    });

    test('ahorro por oferta viaja como descuento', () {
      final l = linea(precio: 80, cantidad: 2, completo: 100);
      final b = VentaBuilder.construir(datos([l], [FormaPagoPos(id: 1, descripcion: 'E', total: 500)]));
      expect((b['lotePos'] as Map)['descuento'], 40);
      expect((b['transaccionDetalle'] as List)[0]['precioCompleto'], 100);
    });
  });

  group('errorVentaSeries', () {
    SerieDisponible s(int id, [String n = 'X']) => SerieDisponible(articuloSerieId: id, numeroSerie: '$n$id');

    test('sin artículos serializados no hay error', () {
      expect(errorVentaSeries([linea()], modoDevolucion: false), isNull);
    });
    test('falta capturar series', () {
      final l = linea(serie: true, cantidad: 2)..series = [s(1)];
      expect(errorVentaSeries([l], modoDevolucion: false), contains('1 de 2'));
    });
    test('cantidad fraccionaria no es válida', () {
      final l = linea(serie: true, cantidad: 1.5);
      expect(errorVentaSeries([l], modoDevolucion: false), contains('enteras positivas'));
    });
    test('unidad invalidada', () {
      final l = linea(serie: true)..series = [s(1)..invalidada = true];
      expect(errorVentaSeries([l], modoDevolucion: false), contains('Revise las unidades'));
    });
    test('serie repetida entre líneas', () {
      final a = linea(id: 1, serie: true)..series = [s(1)];
      final b = linea(id: 2, serie: true)..series = [s(1)];
      expect(errorVentaSeries([a, b], modoDevolucion: false), contains('repetir'));
    });
    test('no se mezclan devoluciones con series', () {
      expect(errorVentaSeries([linea(serie: true)], modoDevolucion: true), contains('mezclar'));
    });
    test('captura completa y válida', () {
      final l = linea(serie: true, cantidad: 2)..series = [s(1), s(2)];
      expect(errorVentaSeries([l], modoDevolucion: false), isNull);
    });
  });
}
