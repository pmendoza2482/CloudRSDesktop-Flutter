import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_base.dart';

double _d(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;

/// Mensaje de error como `mensajeErrorSeries` de la web (message, validaciones o título).
String mensajeSeries(Object e) {
  if (e is ApiException) return e.message;
  return 'No fue posible completar la operación. Verifique el estado antes de reintentar.';
}

/// Fila del listado de compras / ingresos / salidas.
class DocumentoItem {
  const DocumentoItem({
    required this.id,
    required this.numero,
    required this.estado,
    this.desde,
    this.enviarA,
  });
  factory DocumentoItem.fromJson(Map<String, dynamic> j) => DocumentoItem(
    id: entero(j['id']),
    numero: texto(j['transaccionNumero']),
    estado: entero(j['estado']),
    desde: j['desde'] as String?,
    enviarA: j['enviarA'] as String?,
  );
  final int id, estado;
  final String numero;
  final String? desde, enviarA;
}

/// Línea editable de un documento.
class DetalleDoc {
  DetalleDoc({
    this.id,
    required this.articuloId,
    this.codigo,
    required this.descripcion,
    required this.cantidad,
    required this.costo,
    required this.tasa,
    this.movimientoCapitalId,
  });
  int? id;
  final int articuloId;
  final String? codigo;
  final String descripcion;
  double cantidad, costo, tasa;
  final int? movimientoCapitalId;
  bool requiereSerie = false;

  double get importe => cantidad * costo;
  double get impuesto => tasa != 0 ? (importe * tasa) / 100 : 0;
}

class ProveedorArticuloRes {
  const ProveedorArticuloRes({
    required this.perteneceProveedor,
    this.data,
    this.mensaje,
  });
  final bool perteneceProveedor;
  final String? mensaje;
  final DetalleDoc? data;
}

class DetallePendiente {
  const DetallePendiente({
    required this.detalleId,
    required this.articuloId,
    required this.codigo,
    required this.descripcion,
    required this.requiereSerie,
    required this.cantidadOrdenada,
    required this.cantidadRecibida,
    required this.cantidadPendiente,
  });
  factory DetallePendiente.fromJson(Map<String, dynamic> j) => DetallePendiente(
    detalleId: entero(j['detalleId']),
    articuloId: entero(j['articuloId']),
    codigo: texto(j['codigo']),
    descripcion: texto(j['descripcion']),
    requiereSerie: booleano(j['requiereSerie']),
    cantidadOrdenada: _d(j['cantidadOrdenada']),
    cantidadRecibida: _d(j['cantidadRecibida']),
    cantidadPendiente: _d(j['cantidadPendiente']),
  );
  final int detalleId, articuloId;
  final String codigo, descripcion;
  final bool requiereSerie;
  final double cantidadOrdenada, cantidadRecibida, cantidadPendiente;
}

class RecepcionPendiente {
  const RecepcionPendiente({
    required this.compraId,
    required this.numero,
    required this.estado,
    required this.estadoRecepcion,
    required this.detalles,
  });
  factory RecepcionPendiente.fromJson(Map<String, dynamic> j) =>
      RecepcionPendiente(
        compraId: entero(j['compraId']),
        numero: texto(j['numero']),
        estado: entero(j['estado']),
        estadoRecepcion: texto(j['estadoRecepcion']),
        detalles: (j['detalles'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => DetallePendiente.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
  final int compraId, estado;
  final String numero, estadoRecepcion;
  final List<DetallePendiente> detalles;

  /// Editable solo si está abierta y no ha recibido mercancía.
  bool get editable =>
      estado == 0 && !detalles.any((d) => d.cantidadRecibida > 0);
}

class LineaComprobante {
  const LineaComprobante({
    required this.detalleId,
    required this.lineaCompra,
    required this.cantidad,
    required this.costo,
    required this.series,
  });
  final int detalleId, lineaCompra;
  final double cantidad, costo;
  final List<String> series;
}

class Comprobante {
  const Comprobante({
    required this.recepcionId,
    required this.compraId,
    required this.solicitudId,
    this.fecha,
    this.referencia,
    required this.lineas,
  });
  factory Comprobante.fromJson(Map<String, dynamic> j) => Comprobante(
    recepcionId: entero(j['recepcionId']),
    compraId: entero(j['compraId']),
    solicitudId: texto(j['solicitudId']),
    fecha: DateTime.tryParse(texto(j['fechaUtc'])),
    referencia: j['referencia'] as String?,
    lineas: (j['detalles'] as List? ?? const []).whereType<Map>().map((e) {
      return LineaComprobante(
        detalleId: entero(e['detalleId']),
        lineaCompra: entero(e['transaccionInventarioDetalleId']),
        cantidad: _d(e['cantidad']),
        costo: _d(e['costoUnitario']),
        series: (e['series'] as List? ?? const [])
            .whereType<Map>()
            .map((s) => texto(s['numeroSerie']))
            .toList(),
      );
    }).toList(),
  );
  final int recepcionId, compraId;
  final String solicitudId;
  final DateTime? fecha;
  final String? referencia;
  final List<LineaComprobante> lineas;
}

class RecepcionResumen {
  const RecepcionResumen({
    required this.id,
    this.fecha,
    required this.usuarioId,
    this.referencia,
    required this.lineas,
  });
  final int id, usuarioId, lineas;
  final DateTime? fecha;
  final String? referencia;
}

class HistorialRecepciones {
  const HistorialRecepciones(this.items, this.total, this.paginas, this.pagina);
  final List<RecepcionResumen> items;
  final int total, paginas, pagina;
}

/// Compras (tipo 0), Ingresos (2) y Salidas (3): `TransaccionesInventarioControllerr`.
class ComprasRepository extends ApiBase {
  ComprasRepository(super.dio);

  static const _base = '/TransaccionesInventarioControllerr';

  Future<Pagina<DocumentoItem>> documentos({
    required int tipo,
    required int estado,
    required int pagina,
    int tamano = 10,
    String? filtro,
  }) => listado(
    _base,
    DocumentoItem.fromJson,
    pagina: pagina,
    tamano: tamano,
    filtro: filtro,
    extra: {'tipo': tipo, 'estado': estado},
    fallo: 'No fue posible cargar las compras. Verifica que la API esté disponible y CORS habilitado.',
  );

  Future<Map<String, dynamic>> porId(int id) => llamar(() async {
    final r = await dio.get<dynamic>('$_base/$id');
    final m = mapa(r.data, 'No fue posible obtener la compra.');
    final d = m['data'];
    if (d is! Map) throw ApiException('No fue posible obtener la compra.');
    return Map<String, dynamic>.from(d);
  }, 'No fue posible obtener la compra. Verifica que la API esté disponible.');

  Future<void> crear(Map<String, dynamic> dto) => llamar(() async {
    final r = await dio.post<dynamic>(_base, data: dto);
    _validar(r.data);
  }, 'No fue posible crear la compra. Verifica que la API esté disponible.');

  Future<void> editar(int id, Map<String, dynamic> dto) => llamar(() async {
    final r = await dio.put<dynamic>('$_base/$id', data: dto);
    _validar(r.data);
  }, 'No fue posible actualizar la compra.');

  void _validar(dynamic d) {
    if (d is Map && d['success'] == false) {
      throw ApiException(
        ApiBase.conDetalle(
          d['message'] as String? ?? 'No fue posible guardar el documento.',
          d['errors'],
        ),
      );
    }
  }

  /// `GET /ProveedorArticulo/ObtenerProveedorArticulo`.
  Future<ProveedorArticuloRes> proveedorArticulo(
    String codigo,
    int proveedorId,
  ) => llamar(
    () async {
      final r = await dio.get<dynamic>(
        '/ProveedorArticulo/ObtenerProveedorArticulo',
        queryParameters: {'codigo': codigo, 'proveedorId': proveedorId},
      );
      final d = r.data;
      if (d is! Map) throw ApiException('Respuesta inválida del servidor.');
      if (d['success'] != true) {
        throw ApiException(
          texto(d['message']).isEmpty
              ? 'No fue posible obtener el artículo.'
              : texto(d['message']),
        );
      }
      final x = d['data'];
      if (x is! Map) {
        return ProveedorArticuloRes(
          perteneceProveedor: false,
          mensaje: d['message'] as String?,
        );
      }
      return ProveedorArticuloRes(
        perteneceProveedor: d['perteneceProveedor'] == true,
        data: DetalleDoc(
          articuloId: entero(x['articuloId']),
          codigo: (x['codigo'] as String?) ?? codigo,
          descripcion: texto(x['descripcionArticulo']),
          cantidad: _d(x['cantidadOrdenada']) > 0
              ? _d(x['cantidadOrdenada'])
              : 1,
          costo: _d(x['costo']),
          tasa: _d(x['impuesto']),
        ),
      );
    },
    'No fue posible obtener la información del artículo. Verifica que la API esté disponible.',
  );

  // ---- recepciones
  Future<RecepcionPendiente> recepcionPendiente(int id) => llamar(() async {
    final r = await dio.get<dynamic>('/compras/$id/recepcion-pendiente');
    final m = mapa(r.data, mensajeSeriesDefecto);
    final d = m['data'];
    if (d is! Map) throw ApiException(mensajeSeriesDefecto);
    return RecepcionPendiente.fromJson(Map<String, dynamic>.from(d));
  }, mensajeSeriesDefecto);

  static const mensajeSeriesDefecto =
      'No fue posible completar la operación. Verifique el estado antes de reintentar.';

  /// Confirma una entrega. Conserva `statusCode` y `codigos` para decidir si se puede revisar.
  Future<Comprobante> confirmarRecepcion(
    int id,
    Map<String, dynamic> solicitud,
  ) async {
    try {
      final r = await dio.post<dynamic>(
        '/compras/$id/recepciones',
        data: solicitud,
        options: Options(sendTimeout: const Duration(seconds: 30)),
      );
      final d = r.data;
      if (d is! Map || d['success'] != true || d['data'] is! Map) {
        final cod = d is Map && d['errors'] is List
            ? (d['errors'] as List).map((e) => '$e').toList()
            : <String>[];
        throw ApiException(
          d is Map && texto(d['message']).isNotEmpty
              ? texto(d['message'])
              : mensajeSeriesDefecto,
          codigos: cod,
          statusCode: 200,
        );
      }
      return Comprobante.fromJson(Map<String, dynamic>.from(d['data'] as Map));
    } on DioException catch (e) {
      throw ApiException.desde(e, porDefecto: mensajeSeriesDefecto);
    }
  }

  Future<Comprobante> comprobante(int recepcionId) => llamar(() async {
    final r = await dio.get<dynamic>('/recepciones-inventario/$recepcionId');
    final m = mapa(r.data, mensajeSeriesDefecto);
    final d = m['data'];
    if (d is! Map) throw ApiException(mensajeSeriesDefecto);
    return Comprobante.fromJson(Map<String, dynamic>.from(d));
  }, mensajeSeriesDefecto);

  Future<HistorialRecepciones> historial(int compraId, int pagina) =>
      llamar(() async {
        final r = await dio.get<dynamic>(
          '/compras/$compraId/recepciones',
          queryParameters: {'pageNumber': pagina, 'pageSize': 20},
        );
        final m = mapa(r.data, mensajeSeriesDefecto);
        final d = m['data'];
        if (d is! Map) throw ApiException(mensajeSeriesDefecto);
        final items = (d['items'] as List? ?? const [])
            .whereType<Map>()
            .map(
              (e) => RecepcionResumen(
                id: entero(e['recepcionId']),
                fecha: DateTime.tryParse(texto(e['fechaUtc'])),
                usuarioId: entero(e['usuarioId']),
                referencia: e['referencia'] as String?,
                lineas: entero(e['totalLineas']),
              ),
            )
            .toList();
        return HistorialRecepciones(
          items,
          entero(d['totalItems']),
          entero(d['totalPages']),
          entero(d['currentPage'], pagina),
        );
      }, mensajeSeriesDefecto);
}

final comprasRepositoryProvider = Provider<ComprasRepository>(
  (ref) => ComprasRepository(ref.watch(dioProvider)),
);
