import 'dart:convert';

import '../data/pos_models.dart';
import 'cart_line.dart';

double _n(dynamic v) {
  final x = v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
  return x != null && x.isFinite ? x : 0;
}

double? _opt(dynamic v) => v == null ? null : _n(v);

/// Instantánea del carrito para "Poner en espera". El formato (versión 1) es el mismo que usa
/// la web, de modo que una factura puesta en espera en un cliente puede recuperarse en el otro.
class EsperaSnapshot {
  const EsperaSnapshot({required this.cliente, required this.lineas});
  final Cliente? cliente;
  final List<CartLine> lineas;

  static Map<String, dynamic> lineaAJson(CartLine d) => {
        'articuloId': d.articuloId,
        'codigo': d.codigo,
        'descripcion': d.descripcion,
        'precio': d.precio,
        'precioCompleto': d.precioCompleto,
        'enOferta': d.enOferta,
        'costo': d.costo,
        'impuestoId': d.impuestoId,
        'existencia': d.existencia,
        'requiereSerie': d.requiereSerie,
        'articuloSeries': [
          for (final s in d.series)
            {'articuloSerieId': s.articuloSerieId, 'numeroSerie': s.numeroSerie, 'invalidada': s.invalidada}
        ],
        'cantidad': d.cantidad,
        'subtotalUnitario': d.subtotalUnitario,
        'impuestoUnitario': d.impuestoUnitario,
        'totalUnitario': d.totalUnitario,
        'subtotal': d.subtotal,
        'total': d.total,
        'comision': d.comision,
        'vendedorId': d.vendedorId,
        'precioA': d.precioA,
        'precioB': d.precioB,
        'precioC': d.precioC,
        'precioLimiteInferior': d.precioLimiteInferior,
        'precioOferta': d.precioOferta,
      };

  static CartLine lineaDesdeJson(Map<String, dynamic> j) {
    final l = CartLine(
      articuloId: _n(j['articuloId']).toInt(),
      codigo: (j['codigo'] ?? '').toString(),
      descripcion: (j['descripcion'] ?? '').toString(),
      precio: _n(j['precio']),
      precioCompleto: _n(j['precioCompleto'] ?? j['precio']),
      impuestoId: _n(j['impuestoId']).toInt(),
      cantidad: _n(j['cantidad']),
      enOferta: j['enOferta'] == true,
      costo: _n(j['costo']),
      existencia: _n(j['existencia']),
      requiereSerie: j['requiereSerie'] == true,
      precioLimiteInferior: _opt(j['precioLimiteInferior']),
      comision: _n(j['comision']),
      vendedorId: (j['vendedorId'] as num?)?.toInt(),
      precioA: _opt(j['precioA']),
      precioB: _opt(j['precioB']),
      precioC: _opt(j['precioC']),
      precioOferta: _opt(j['precioOferta']),
    );
    l.subtotalUnitario = _n(j['subtotalUnitario']);
    l.impuestoUnitario = _n(j['impuestoUnitario']);
    l.totalUnitario = _n(j['totalUnitario']);
    l.subtotal = _n(j['subtotal']);
    l.total = _n(j['total']);
    final series = j['articuloSeries'];
    if (series is List) {
      l.series = [
        for (final s in series.whereType<Map>())
          SerieDisponible(
            articuloSerieId: _n(s['articuloSerieId']).toInt(),
            numeroSerie: (s['numeroSerie'] ?? '').toString(),
            invalidada: s['invalidada'] == true,
          )
      ];
    }
    return l;
  }

  String toPayload() => jsonEncode({
        'version': 1,
        'guardadaUtc': DateTime.now().toUtc().toIso8601String(),
        'cliente': cliente == null
            ? null
            : {
                'id': cliente!.id,
                'numeroCuenta': cliente!.numeroCuenta,
                'nombres': cliente!.nombres,
                'apellidos': cliente!.apellidos,
                'telefono': '',
              },
        'detalles': [for (final d in lineas) lineaAJson(d)],
      });

  /// null si el payload no es válido (versión distinta, sin líneas, JSON roto).
  static EsperaSnapshot? tryParse(String payload) {
    try {
      final j = jsonDecode(payload);
      if (j is! Map || j['version'] != 1) return null;
      final det = j['detalles'];
      if (det is! List || det.isEmpty) return null;
      final c = j['cliente'];
      return EsperaSnapshot(
        cliente: c is Map
            ? Cliente(
                id: _n(c['id']).toInt(),
                numeroCuenta: (c['numeroCuenta'] ?? '').toString(),
                nombres: (c['nombres'] ?? '').toString(),
                apellidos: (c['apellidos'] ?? '').toString(),
              )
            : null,
        lineas: [for (final d in det.whereType<Map>()) lineaDesdeJson(Map<String, dynamic>.from(d))],
      );
    } catch (_) {
      return null;
    }
  }
}

/// Cliente reconstruido solo con nombre (como `construirClienteMinimo` de la web).
Cliente clienteMinimo(int? id, String nombreCompleto) {
  final partes = nombreCompleto.split(' ').where((p) => p.isNotEmpty).toList();
  final corte = partes.isEmpty ? 0 : (partes.length - 1).clamp(1, partes.length);
  return Cliente(
    id: id ?? 0,
    numeroCuenta: '',
    nombres: partes.take(corte).join(' '),
    apellidos: partes.length > 1 ? partes.skip(corte).join(' ') : '',
  );
}
