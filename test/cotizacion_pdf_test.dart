import 'package:cloudrsdesktop/features/pos/data/cotizacion_models.dart';
import 'package:cloudrsdesktop/features/pos/data/cotizacion_pdf.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final c = Cotizacion(
    id: 1,
    numero: 'COT-00000010',
    fechaUtc: '2026-12-11T03:30:00Z',
    venceUtc: '2026-12-18T03:30:00Z',
    estado: 'Convertida',
    nombreCliente: 'MARCO TULIO MEDINA',
    contacto: '33901-210',
    tienda: 'BITIACHESS',
    direccion: 'COLONIA SAN CARLOS DE SULA',
    telefono: '25501245',
    impuestoIncluidoEnPrecio: true,
    subtotal: 5642.83,
    descuento: 130,
    impuestos: 652.17,
    total: 6295,
    detalles: const [
      CotizacionDetalle(renglon: 1, articuloId: 1, codigo: '0006', descripcion: 'Tablero de Ajedrez', cantidad: 1, precioCompleto: 1050, precio: 920, total: 920, descuento: 130),
      CotizacionDetalle(renglon: 2, articuloId: 2, codigo: '10121210', descripcion: 'JUEGO DE COMEDOR NEGRO', cantidad: 1, precioCompleto: 5000, precio: 5000, impuestoId: 1, tasaImpuesto: 15, impuesto: 652.17, total: 5000),
    ],
  );

  test('formatea fecha en hora de Tegucigalpa', () {
    expect(CotizacionPdf.fecha(c.fechaUtc), '10 dic 2026, 9:30 p. m.');
  });

  test('totales agrupan impuestos', () {
    final t = CotizacionPdf.totales(c);
    expect(t.last, ('TOTAL A COTIZAR', 'L. 6,295.00'));
    expect(t.any((x) => x.$1 == 'Impuesto 15%' && x.$2 == 'L. 652.17'), isTrue);
  });

  test('genera un PDF válido', () async {
    final bytes = await CotizacionPdf.generar(c, ciudad: 'SAN PEDRO SULA');
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });
}
