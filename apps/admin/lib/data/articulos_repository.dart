import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_base.dart';

double? _num(dynamic v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

/// Fila del listado de artículos (`ArticulosComponent`).
class ArticuloItem {
  const ArticuloItem({
    required this.id,
    required this.codigo,
    required this.descripcion,
    required this.precio,
    this.cantidad,
    this.cantidadFisica,
    this.cantidadReservada,
    this.cantidadDisponible,
  });
  factory ArticuloItem.fromJson(Map<String, dynamic> j) => ArticuloItem(
    id: entero(j['id']),
    codigo: texto(j['codigo']),
    descripcion: texto(j['descripcion']),
    precio: _num(j['precio']) ?? 0,
    cantidad: _num(j['cantidad']),
    cantidadFisica: _num(j['cantidadFisica']),
    cantidadReservada: _num(j['cantidadReservada']),
    cantidadDisponible: _num(j['cantidadDisponible']),
  );
  final int id;
  final String codigo, descripcion;
  final double precio;
  final double? cantidad, cantidadFisica, cantidadReservada, cantidadDisponible;
}

/// Elemento de combo (`id` + etiqueta) de impuestos, departamentos, categorías y proveedores.
class OpcionCombo {
  const OpcionCombo(this.id, this.texto);
  final int id;
  final String texto;
}

/// `GET /articulos/{id}/seguimiento-series`.
class SeguimientoSeries {
  const SeguimientoSeries({
    required this.requiereSerie,
    this.garantiaMeses,
    this.garantiaCondiciones,
    required this.puedeCambiarRequiereSerie,
  });
  factory SeguimientoSeries.fromJson(Map<String, dynamic> j) =>
      SeguimientoSeries(
        requiereSerie: booleano(j['requiereSerie']),
        garantiaMeses: j['garantiaMeses'] == null
            ? null
            : entero(j['garantiaMeses']),
        garantiaCondiciones: j['garantiaCondiciones'] as String?,
        puedeCambiarRequiereSerie: j['puedeCambiarRequiereSerie'] != false,
      );
  final bool requiereSerie, puedeCambiarRequiereSerie;
  final int? garantiaMeses;
  final String? garantiaCondiciones;
}

class SerieArticulo {
  const SerieArticulo({
    required this.numeroSerie,
    required this.situacion,
    required this.condicion,
    this.fecha,
  });
  factory SerieArticulo.fromJson(Map<String, dynamic> j) => SerieArticulo(
    numeroSerie: texto(j['numeroSerie']),
    situacion: entero(j['situacion']),
    condicion: entero(j['condicion']),
    fecha: DateTime.tryParse(texto(j['fechaUtc'])),
  );
  final String numeroSerie;
  final int situacion, condicion;
  final DateTime? fecha;

  String get situacionTexto =>
      const [
        'En inventario',
        'Entregada al cliente',
        'Devuelta al proveedor',
        'Dada de baja',
      ].elementAtOrNull(situacion) ??
      'Situación $situacion';

  String get condicionTexto =>
      const [
        'Apta para venta',
        'En revisión',
        'Defectuosa',
      ].elementAtOrNull(condicion) ??
      'Condición $condicion';
}

class MovimientoArticulo {
  const MovimientoArticulo({
    required this.tipo,
    required this.cantidad,
    this.fecha,
    this.ocNumero,
    this.referencia,
    this.transaccionId,
    this.inventarioFisicoId,
  });
  factory MovimientoArticulo.fromJson(Map<String, dynamic> j) =>
      MovimientoArticulo(
        tipo: texto(j['tipo']),
        cantidad: _num(j['cantidad']) ?? 0,
        fecha: DateTime.tryParse(texto(j['fecha'])),
        ocNumero: j['ocNumero'] as String?,
        referencia: j['referencia'] as String?,
        transaccionId: j['transaccionId'] == null
            ? null
            : entero(j['transaccionId']),
        inventarioFisicoId: j['inventarioFisicoId'] == null
            ? null
            : entero(j['inventarioFisicoId']),
      );
  final String tipo;
  final double cantidad;
  final DateTime? fecha;
  final String? ocNumero, referencia;
  final int? transaccionId, inventarioFisicoId;

  String get tipoTexto => switch (tipo) {
    'Compra' => 'Compra / OC',
    'Devolucion' => 'Devolución',
    'InventarioFisico' => 'Inventario físico',
    _ => tipo,
  };
}

class ReporteMovimientos {
  const ReporteMovimientos({
    required this.items,
    required this.totalItems,
    required this.totalPages,
    required this.currentPage,
    required this.totalEntradas,
    required this.totalSalidas,
    required this.neto,
  });
  final List<MovimientoArticulo> items;
  final int totalItems, totalPages, currentPage;
  final double totalEntradas, totalSalidas, neto;
}

class ProveedorDeArticulo {
  const ProveedorDeArticulo({
    required this.id,
    required this.proveedor,
    required this.referencia,
    this.costo,
    this.impuesto,
  });
  factory ProveedorDeArticulo.fromJson(Map<String, dynamic> j) =>
      ProveedorDeArticulo(
        id: entero(j['id']),
        proveedor: texto(j['proveedor']),
        referencia: texto(j['referencia']),
        costo: _num(j['costo']),
        impuesto: _num(j['impuesto']),
      );
  final int id;
  final String proveedor, referencia;
  final double? costo, impuesto;
}

class ArticulosRepository extends ApiBase {
  ArticulosRepository(super.dio);

  /// `GET /Articulos/ObtenerArticulos`: la web admite varias formas de respuesta.
  Future<Pagina<ArticuloItem>> articulos({
    required int pagina,
    int tamano = 10,
    String? filtro,
  }) => llamar(
    () async {
      final r = await dio.get<dynamic>(
        '/Articulos/ObtenerArticulos',
        queryParameters: {
          'pageNumber': pagina,
          'page': pagina,
          'pageSize': tamano,
          if (filtro != null && filtro.trim().isNotEmpty)
            'filtro': filtro.trim(),
        },
      );
      final d = r.data;
      List raw = const [];
      int? total, paginas, actual;
      if (d is List) {
        raw = d;
      } else if (d is Map) {
        if (d['success'] == false) {
          throw ApiException(
            texto(d['message']).isEmpty
                ? 'No fue posible cargar los artículos.'
                : texto(d['message']),
          );
        }
        final env = d['data'] is Map ? d['data'] as Map : null;
        final lista =
            d['items'] ??
            env?['items'] ??
            (d['data'] is List ? d['data'] : null) ??
            d['result'] ??
            d['value'] ??
            d['records'] ??
            d['articulos'];
        if (lista is List) raw = lista;
        total = (env?['totalItems'] ?? d['totalCount']) as int?;
        paginas = env?['totalPages'] as int?;
        actual = env?['currentPage'] as int?;
      }
      final items = raw
          .whereType<Map>()
          .map((e) => ArticuloItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      final t = total ?? items.length;
      return Pagina<ArticuloItem>(
        items: items,
        total: t,
        totalPaginas: paginas ?? (tamano > 0 ? (t / tamano).ceil() : 1),
        paginaActual: actual ?? pagina,
      );
    },
    'No fue posible cargar los artículos. Verifica que la API esté disponible.',
  );

  /// El detalle puede venir dentro de `data` o directamente (como acepta la web).
  Future<Map<String, dynamic>> porId(int id) => llamar(() async {
    final r = await dio.get<dynamic>('/Articulos/$id');
    final d = r.data;
    if (d is Map && d['success'] == false) {
      throw ApiException(
        ApiBase.conDetalle(
          d['message'] as String? ?? 'No fue posible obtener el artículo.',
          d['errors'],
        ),
      );
    }
    final inner = d is Map ? (d['data'] ?? d) : null;
    if (inner is! Map) {
      throw ApiException('No fue posible obtener el artículo.');
    }
    return Map<String, dynamic>.from(inner);
  }, 'No fue posible obtener el artículo.');

  /// Crea el artículo y devuelve su id (la web exige un entero positivo).
  Future<int> crear(Map<String, dynamic> dto) => llamar(() async {
    final r = await dio.post<dynamic>('/Articulos/CrearArticulos', data: dto);
    final m = mapa(r.data, 'No fue posible crear el artículo.');
    final id = entero(m['data']);
    if (id <= 0) {
      throw ApiException(
        'Artículo creado, configuración pendiente: la respuesta no contiene un ID válido. '
        'Consulte el catálogo antes de repetir.',
      );
    }
    return id;
  }, 'Error al crear el artículo.');

  Future<void> actualizar(int id, Map<String, dynamic> dto) => llamar(() async {
    final r = await dio.put<dynamic>('/Articulos/Actualizar/$id', data: dto);
    mapa(r.data, 'No fue posible actualizar el artículo.');
  }, 'Error al actualizar el artículo.');

  Future<Map<String, String>> etiquetas() async {
    try {
      final r = await dio.get<dynamic>('/Articulos/ObtenerEtiquetas');
      final d = r.data is Map ? (r.data as Map)['data'] : null;
      if (d is! Map) return const {};
      return {
        for (final e in d.entries)
          if ('${e.value ?? ''}'.isNotEmpty) '${e.key}': '${e.value}',
      };
    } catch (_) {
      return const {}; // opcionales: se usan los nombres por defecto
    }
  }

  // ---- series y garantía
  Future<SeguimientoSeries> seguimiento(int id) => llamar(
    () async {
      final r = await dio.get<dynamic>('/articulos/$id/seguimiento-series');
      final m = mapa(r.data, 'No fue posible consultar el seguimiento.');
      final d = m['data'];
      if (d is! Map) {
        throw ApiException('No fue posible consultar el seguimiento.');
      }
      return SeguimientoSeries.fromJson(Map<String, dynamic>.from(d));
    },
    'No fue posible completar la operación. Verifique el estado antes de reintentar.',
  );

  Future<void> configurarSeguimiento(
    int id, {
    required bool requiereSerie,
    int? garantiaMeses,
    String? garantiaCondiciones,
  }) => llamar(
    () async {
      final r = await dio.put<dynamic>(
        '/articulos/$id/seguimiento-series',
        data: {
          'requiereSerie': requiereSerie,
          'garantiaMeses': garantiaMeses,
          'garantiaCondiciones': garantiaCondiciones,
        },
      );
      mapa(r.data, 'No fue posible guardar el seguimiento.');
    },
    'No fue posible completar la operación. Verifique el estado antes de reintentar.',
  );

  Future<Pagina<SerieArticulo>> series(
    int id, {
    required int pagina,
    String? serie,
  }) => llamar(() async {
    final r = await dio.get<dynamic>(
      '/articulos/$id/series',
      queryParameters: {
        'pageNumber': pagina,
        'pageSize': 20,
        if (serie != null && serie.trim().isNotEmpty) 'numeroSerie': serie,
      },
    );
    final m = mapa(r.data, 'No fue posible consultar las series.');
    final d = m['data'];
    if (d is! Map) return Pagina.vacia<SerieArticulo>();
    final items = (d['items'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => SerieArticulo.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    return Pagina(
      items: items,
      total: entero(d['totalItems'], items.length),
      totalPaginas: entero(d['totalPages'], 1),
      paginaActual: entero(d['currentPage'], pagina),
    );
  }, 'No fue posible consultar las series.');

  // ---- movimientos
  Future<ReporteMovimientos> movimientos(
    int id, {
    required int pagina,
    required int tamano,
    String? desde,
    String? hasta,
    String? tipo,
  }) => llamar(() async {
    final r = await dio.get<dynamic>(
      '/reportes/movimientos-articulo',
      queryParameters: {
        'articuloId': id,
        'pageNumber': pagina,
        'pageSize': tamano,
        if (desde != null && desde.isNotEmpty) 'fechaDesde': desde,
        if (hasta != null && hasta.isNotEmpty) 'fechaHasta': hasta,
        if (tipo != null && tipo.isNotEmpty) 'tipo': tipo,
      },
    );
    final m = mapa(r.data, 'No fue posible generar el reporte de movimientos.');
    final d = m['data'];
    if (d is! Map) {
      throw ApiException('No fue posible generar el reporte de movimientos.');
    }
    return ReporteMovimientos(
      items: (d['items'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => MovimientoArticulo.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      totalItems: entero(d['totalItems']),
      totalPages: entero(d['totalPages']),
      currentPage: entero(d['currentPage'], pagina),
      totalEntradas: _num(d['totalEntradas']) ?? 0,
      totalSalidas: _num(d['totalSalidas']) ?? 0,
      neto: _num(d['movimientoNeto']) ?? 0,
    );
  }, 'Error al generar el reporte de movimientos.');

  // ---- proveedores del artículo
  Future<List<ProveedorDeArticulo>> proveedoresDe(int articuloId) =>
      llamar(() async {
        final r = await dio.get<dynamic>(
          '/ProveedorArticulo/PorArticulo/$articuloId',
        );
        final m = mapa(
          r.data,
          'No fue posible obtener los proveedores del artículo.',
        );
        return (m['data'] as List? ?? const [])
            .whereType<Map>()
            .map(
              (e) => ProveedorDeArticulo.fromJson(Map<String, dynamic>.from(e)),
            )
            .toList();
      }, 'Error al obtener los proveedores del artículo.');

  Future<String> asociarProveedor({
    required int articuloId,
    required int proveedorId,
    required double costo,
    required String referencia,
  }) => escribir(
    () => dio.post<dynamic>(
      '/ProveedorArticulo/CrearRelacionArticulo',
      data: {
        'articuloId': articuloId,
        'proveedorId': proveedorId,
        'costo': costo,
        'referencia': referencia,
      },
    ),
    fallo: 'No fue posible asociar el proveedor al artículo.',
    ok: 'Proveedor asociado al artículo correctamente.',
  );

  // ---- combos
  Future<List<OpcionCombo>> _combo(
    String ruta,
    String Function(Map<String, dynamic>) etiqueta, {
    Map<String, dynamic>? query,
  }) async {
    try {
      final r = await dio.get<dynamic>(ruta, queryParameters: query);
      final d = r.data is Map ? (r.data as Map)['data'] : null;
      if (d is! List) return const [];
      return [
        for (final e in d.whereType<Map>())
          OpcionCombo(entero(e['id']), etiqueta(Map<String, dynamic>.from(e))),
      ];
    } catch (_) {
      return const []; // como la web: un combo que falla queda vacío
    }
  }

  Future<List<OpcionCombo>> impuestosCombo() => _combo(
    '/Impuestos/ObtenerImpuestosCombo',
    (e) => texto(e['descripcion']),
  );

  Future<List<OpcionCombo>> departamentosCombo() => _combo(
    '/Departamentos/ObtenerDepartamentosCombo',
    (e) => texto(e['nombre']),
  );

  Future<List<OpcionCombo>> categoriasPorDepartamento(int departamentoId) =>
      _combo(
        '/Categorias/ObtenerCategoriasPorDepartamento',
        (e) => texto(e['nombre']),
        query: {'departamentoId': departamentoId},
      );

  Future<List<OpcionCombo>> proveedoresCombo() => _combo(
    '/Proveedores/ObtenerProveedoresCombo',
    (e) => '${texto(e['nombres'])} ${texto(e['apellidos'])}'.trim(),
  );
}

final articulosRepositoryProvider = Provider<ArticulosRepository>(
  (ref) => ArticulosRepository(ref.watch(dioProvider)),
);

/// Etiquetas personalizadas de artículo (`SUBDESCRIPCION1_LABEL`, `NUMEROPERSONALIZADO1_LABEL`…).
final etiquetasArticuloProvider =
    FutureProvider.autoDispose<Map<String, String>>(
      (ref) => ref.read(articulosRepositoryProvider).etiquetas(),
    );
