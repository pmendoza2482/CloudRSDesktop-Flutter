import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/reportes/reporte_modelo.dart';
import 'api_base.dart';

/// Reportes del Administrador (`/Reportes/*` y `/credito/reportes/*`).
class ReportesRepository extends ApiBase {
  ReportesRepository(super.dio);

  List<Map<String, dynamic>> _filas(dynamic l) => (l as List? ?? const [])
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .toList();

  /// POST que devuelve `data` como lista (compras) o como página `{items,totales,...}`.
  Future<ReporteTabla> tabla(
    String ruta,
    Map<String, dynamic> cuerpo, {
    String fallo = 'No fue posible generar el reporte.',
  }) => llamar(() async {
    final r = await dio.post<dynamic>(ruta, data: cuerpo);
    final d = r.data;
    if (d is! Map) throw ApiException('Respuesta inválida del servidor.');
    if (d['success'] != true || d['data'] == null) {
      throw ApiException(
        ApiBase.conDetalle(d['message'] as String? ?? fallo, d['errors']),
      );
    }
    final data = d['data'];
    if (data is List) {
      final f = _filas(data);
      return ReporteTabla(
        filas: f,
        totalItems: f.length,
        totalPaginas: 1,
        paginaActual: 1,
      );
    }
    if (data is! Map) throw ApiException(fallo);
    final f = _filas(data['items']);
    return ReporteTabla(
      filas: f,
      totalItems: entero(data['totalItems'], f.length),
      totalPaginas: entero(data['totalPages']),
      paginaActual: entero(data['currentPage'], 1),
      totales: data['totales'] is Map
          ? Map<String, dynamic>.from(data['totales'] as Map)
          : null,
    );
  }, fallo);

  Future<ReporteTabla> compras(Map<String, dynamic> cuerpo) =>
      tabla('/Reportes/compras', cuerpo);
  Future<ReporteTabla> ventas(Map<String, dynamic> cuerpo) =>
      tabla('/Reportes/ventas', cuerpo);
  Future<ReporteTabla> ventasResumidas(Map<String, dynamic> cuerpo) =>
      tabla('/Reportes/ventas/resumen-departamentos', cuerpo);
  Future<ReporteTabla> mejoresClientes(Map<String, dynamic> cuerpo) =>
      tabla('/Reportes/mejores-clientes', cuerpo);

  Future<EstadoCuenta> estadoCuenta(
    int clienteId, {
    String desde = '',
    String hasta = '',
    int pagina = 1,
    int tamano = 20,
  }) => llamar(() async {
    final r = await dio.get<dynamic>(
      '/credito/reportes/clientes/$clienteId/estado-cuenta',
      queryParameters: {
        'pageNumber': pagina,
        'pageSize': tamano,
        if (desde.trim().isNotEmpty) 'desde': desde.trim(),
        if (hasta.trim().isNotEmpty) 'hasta': hasta.trim(),
      },
    );
    final m = mapa(r.data, 'No fue posible obtener el estado de cuenta.');
    final d = m['data'];
    if (d is! Map) {
      throw ApiException('No fue posible obtener el estado de cuenta.');
    }
    final mov = d['movimientos'] is Map ? d['movimientos'] as Map : const {};
    return EstadoCuenta(
      cliente: d['cliente'] is Map
          ? Map<String, dynamic>.from(d['cliente'] as Map)
          : const {},
      resumen: {
        for (final k in const [
          'saldoInicial',
          'cargos',
          'abonos',
          'reintegros',
          'saldoFinal',
        ])
          k: d[k],
      },
      movimientos: _filas(mov['items']),
      totalItems: entero(mov['totalItems']),
      totalPaginas: entero(mov['totalPages']),
      fechaConsultaUtc: d['fechaConsultaUtc'] as String?,
      desde: d['desde'] as String?,
      hasta: d['hasta'] as String?,
    );
  }, 'No fue posible obtener el estado de cuenta.');

  /// Análisis de ventas: `POST /Reportes/ventas/dashboard[/detalle]` (devuelve `data` tal cual).
  Future<Map<String, dynamic>> ventasDashboard(
    Map<String, dynamic> cuerpo, {
    bool detalle = false,
  }) => llamar(() async {
    final r = await dio.post<dynamic>(
      '/Reportes/ventas/dashboard${detalle ? '/detalle' : ''}',
      data: cuerpo,
    );
    final m = mapa(r.data, 'No fue posible obtener el análisis de ventas.');
    final d = m['data'];
    if (d is! Map) {
      throw ApiException('No fue posible obtener el análisis de ventas.');
    }
    return Map<String, dynamic>.from(d);
  }, 'No fue posible obtener el análisis de ventas.');

  // ---- Cartera de crédito
  Future<Cartera> cartera({
    required bool porCliente,
    int? clienteId,
    String filtro = '',
    bool soloVencidos = false,
    int pagina = 1,
    int tamano = 20,
  }) => llamar(() async {
    final f = filtro.trim();
    final r = await dio.get<dynamic>(
      '/credito/reportes/cartera/${porCliente ? 'clientes' : 'facturas'}',
      queryParameters: {
        'pageNumber': pagina,
        'pageSize': tamano,
        if (clienteId != null && clienteId > 0) 'clienteId': clienteId,
        if (f.isNotEmpty) 'filtro': f.length > 100 ? f.substring(0, 100) : f,
        if (soloVencidos) 'soloVencidos': true,
      },
    );
    final m = mapa(r.data, 'No fue posible generar el reporte.');
    final d = m['data'];
    if (d is! Map) throw ApiException('No fue posible generar el reporte.');
    final det = d['detalle'] is Map ? d['detalle'] as Map : const {};
    return Cartera(
      resumen: d['resumen'] is Map
          ? Map<String, dynamic>.from(d['resumen'] as Map)
          : const {},
      fechaConsultaUtc: d['fechaConsultaUtc'] as String?,
      fechaCorte: d['fechaCorte'] as String?,
      filas: _filas(det['items']),
      totalItems: entero(det['totalItems']),
      totalPaginas: entero(det['totalPages']),
      paginaActual: entero(det['currentPage'], pagina),
    );
  }, 'No fue posible generar el reporte.');
}

/// Estado de cuenta de crédito de un cliente (`credito.reportes`).
class EstadoCuenta {
  const EstadoCuenta({
    required this.cliente,
    required this.resumen,
    required this.movimientos,
    required this.totalItems,
    required this.totalPaginas,
    this.fechaConsultaUtc,
    this.desde,
    this.hasta,
  });
  final Map<String, dynamic> cliente, resumen;
  final List<Map<String, dynamic>> movimientos;
  final int totalItems, totalPaginas;
  final String? fechaConsultaUtc, desde, hasta;
}

class Cartera {
  const Cartera({
    required this.resumen,
    required this.filas,
    required this.totalItems,
    required this.totalPaginas,
    required this.paginaActual,
    this.fechaConsultaUtc,
    this.fechaCorte,
  });
  final Map<String, dynamic> resumen;
  final List<Map<String, dynamic>> filas;
  final int totalItems, totalPaginas, paginaActual;
  final String? fechaConsultaUtc, fechaCorte;
}

final reportesRepositoryProvider = Provider<ReportesRepository>(
  (ref) => ReportesRepository(ref.watch(dioProvider)),
);
