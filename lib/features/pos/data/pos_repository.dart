import 'package:dio/dio.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_response.dart';
import 'cotizacion_models.dart';
import 'credito_models.dart';
import 'pedidos_web_models.dart';
import 'pos_models.dart';

/// Acceso a la API para la pantalla POS. Cada método lanza [ApiException] con un
/// mensaje listo para mostrar (se conserva el `message` de negocio del backend).
class PosRepository {
  PosRepository(this._dio);
  final Dio _dio;

  Future<ApiResponse<T>> _get<T>(
    String path,
    T Function(dynamic) parse, {
    Map<String, dynamic>? query,
    String error = 'No fue posible completar la operación.',
  }) async {
    try {
      final r = await _dio.get<dynamic>(path, queryParameters: query);
      return ApiResponse.fromJson(r.data, parse);
    } on DioException catch (e) {
      throw ApiException.desde(e, porDefecto: error);
    }
  }

  Future<ApiResponse<TerminalPos>> terminalPorNumero(int numero) => _get(
    '/Terminal/ObtenerTerminalPOSPorNumero',
    (r) => TerminalPos.fromJson(Map<String, dynamic>.from(r as Map)),
    query: {'numero': numero},
    error: 'No fue posible cargar la configuración de la terminal.',
  );

  /// `data` = id del lote abierto (0/null si no hay).
  Future<ApiResponse<int>> loteAbierto(int terminalId) => _get(
    '/Lote/ObtenerLoteAbierto',
    (r) => (r as num).toInt(),
    query: {'terminalId': terminalId},
    error: 'No fue posible obtener el lote abierto.',
  );

  Future<ApiResponse<ConfiguracionPos>> configuracion() => _get(
    '/Configuracion',
    (r) => ConfiguracionPos.fromJson(Map<String, dynamic>.from(r as Map)),
  );

  Future<ApiResponse<List<ImpuestoPos>>> impuestos() => _get(
    '/Impuestos/ObtenerImpuestosPOS',
    (r) => (r as List)
        .map((e) => ImpuestoPos.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
  );

  Future<ApiResponse<ArticuloPos>> articuloPorCodigo(String codigo) => _get(
    '/Articulos/ObtenerArticuloPOS/${Uri.encodeComponent(codigo)}',
    (r) => ArticuloPos.fromJson(Map<String, dynamic>.from(r as Map)),
    error: 'No fue posible obtener el artículo.',
  );

  Future<ApiResponse<List<FormaPagoPos>>> formasPago() => _get(
    '/FormaPago/ObtenerFormasPagoPOS',
    (r) => (r as List)
        .map((e) => FormaPagoPos.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    error: 'No fue posible obtener las formas de pago.',
  );

  /// Admite las distintas formas de paginación que devuelve el backend.
  Pagina<T> _pagina<T>(dynamic body, T Function(Map<String, dynamic>) parse) {
    List<dynamic> items = const [];
    Map? meta;
    if (body is List) {
      items = body;
    } else if (body is Map) {
      final data = body['data'];
      if (data is Map && data['items'] is List) {
        items = data['items'] as List;
        meta = data;
      } else if (body['items'] is List) {
        items = body['items'] as List;
        meta = body;
      } else if (data is List) {
        items = data;
      }
    }
    final lista = items
        .map((e) => parse(Map<String, dynamic>.from(e as Map)))
        .toList();
    return Pagina(
      items: lista,
      totalItems: (meta?['totalItems'] as num?)?.toInt() ?? lista.length,
      totalPages: (meta?['totalPages'] as num?)?.toInt() ?? 1,
      currentPage: (meta?['currentPage'] as num?)?.toInt() ?? 1,
    );
  }

  Future<Pagina<T>> _buscar<T>(
    String path,
    int page,
    int size,
    String? filtro,
    T Function(Map<String, dynamic>) parse,
    String error,
  ) async {
    try {
      final r = await _dio.get<dynamic>(
        path,
        queryParameters: {
          'pageNumber': page,
          'page': page,
          'pageSize': size,
          if (filtro != null && filtro.trim().isNotEmpty)
            'filtro': filtro.trim(),
        },
      );
      return _pagina(r.data, parse);
    } on DioException catch (e) {
      throw ApiException.desde(e, porDefecto: error);
    }
  }

  Future<Pagina<Cliente>> buscarClientes(
    int page,
    int size,
    String? filtro,
  ) => _buscar(
    '/Clientes/ObtenerClientes',
    page,
    size,
    filtro,
    Cliente.fromJson,
    'No fue posible cargar los clientes. Verifica que la API esté disponible.',
  );

  Future<Pagina<ArticuloLista>> buscarArticulos(
    int page,
    int size,
    String? filtro,
  ) => _buscar(
    '/Articulos/ObtenerArticulos',
    page,
    size,
    filtro,
    ArticuloLista.fromJson,
    'No fue posible cargar los artículos. Verifica que la API esté disponible.',
  );

  Future<ApiResponse<Pagina<SerieDisponible>>> seriesDisponibles(
    int articuloId, {
    String? numeroSerie,
    int page = 1,
    int size = 20,
    int? ordenOnlineId,
  }) async {
    try {
      final serie = numeroSerie?.replaceAll(RegExp(r'^ +| +$'), '');
      final r = await _dio.get<dynamic>(
        '/articulos/$articuloId/series-disponibles',
        queryParameters: {
          'pageNumber': page,
          'pageSize': size,
          if (serie != null && serie.isNotEmpty) 'numeroSerie': serie,
          if (ordenOnlineId != null && ordenOnlineId > 0)
            'ordenOnlineId': ordenOnlineId,
        },
      );
      return ApiResponse.fromJson(
        r.data,
        (raw) =>
            _pagina(raw is Map ? {'data': raw} : raw, SerieDisponible.fromJson),
      );
    } on DioException catch (e) {
      throw ApiException.desde(
        e,
        porDefecto: 'No fue posible consultar las unidades disponibles.',
      );
    }
  }

  /// POST Transaccion/GuardarVenta. Lanza [ApiException] (con `codigos` y `statusCode`) en HTTP 4xx/5xx.
  Future<VentaRespuesta> guardarVenta(Map<String, dynamic> body) async {
    try {
      final r = await _dio.post<dynamic>(
        '/Transaccion/GuardarVenta',
        data: body,
      );
      return _ventaRespuesta(r.data);
    } on DioException catch (e) {
      throw ApiException.desde(
        e,
        porDefecto: 'No fue posible guardar la venta.',
      );
    }
  }

  /// GET transaccion/solicitudes/{id}: confirma si la solicitud ya generó una venta.
  Future<VentaRespuesta> ventaPorSolicitud(String solicitudId) async {
    try {
      final r = await _dio.get<dynamic>(
        '/transaccion/solicitudes/${Uri.encodeComponent(solicitudId)}',
      );
      final b = r.data;
      final data = (b is Map) ? b['data'] : null;
      return VentaRespuesta(
        success: b is Map && b['success'] == true,
        message: b is Map ? b['message'] as String? : null,
        transaccionId: data is Map
            ? ((data['transaccionId'] as num?)?.toInt() ?? 0)
            : 0,
        codigos: _codigos(b),
      );
    } on DioException catch (e) {
      throw ApiException.desde(
        e,
        porDefecto: 'No fue posible consultar la solicitud.',
      );
    }
  }

  VentaRespuesta _ventaRespuesta(dynamic b) {
    if (b is! Map) {
      return const VentaRespuesta(
        success: false,
        message: 'Respuesta inválida del servidor.',
      );
    }
    final d = b['data'];
    return VentaRespuesta(
      success: b['success'] == true,
      message: b['message'] as String?,
      transaccionId: d is num ? d.toInt() : 0,
      codigos: _codigos(b),
    );
  }

  /// `errors` puede ser lista o mapa de listas.
  static List<String> _codigos(dynamic b) {
    final e = b is Map ? b['errors'] : null;
    if (e is List) return e.map((x) => x.toString()).toList();
    if (e is Map) {
      return e.values
          .expand((v) => v is List ? v : [v])
          .map((x) => x.toString())
          .toList();
    }
    return const [];
  }

  Future<ApiResponse<List<SerieVentaFactura>>> seriesVenta(int transaccionId) =>
      _get(
        '/Transaccion/$transaccionId/series',
        (r) => (r as List)
            .map(
              (e) => SerieVentaFactura.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList(),
      );

  /// Ticket HTML de la última transacción del lote.
  Future<ApiResponse<String>> ultimoTicketPorLote(int loteId) => _get(
    '/Diario/lote/$loteId/ultima',
    (r) => ((r as Map)['ticketHtml'] as String?) ?? '',
    error: 'No fue posible obtener el recibo.',
  );

  // ------------------------------------------------------------------ caja

  /// Crea un lote nuevo (abrir, o generar Z al cerrar). `data` = id del lote nuevo.
  Future<ApiResponse<int>> crearLote(int terminalId, int usuarioId) async {
    try {
      final r = await _dio.post<dynamic>(
        '/Lote/Crear',
        queryParameters: {'terminalId': terminalId, 'usuarioId': usuarioId},
      );
      return ApiResponse.fromJson(r.data, (x) => (x as num).toInt());
    } on DioException catch (e) {
      throw ApiException.desde(e, porDefecto: 'No fue posible crear el lote.');
    }
  }

  Future<ApiResponse<bool>> actualizarTotalApertura(int loteId, double total) =>
      _lotePost('/Lote/ActualizarTotalApertura', loteId, total);

  Future<ApiResponse<bool>> actualizarTotalCierre(int loteId, double total) =>
      _lotePost('/Lote/ActualizarTotalCierre', loteId, total);

  Future<ApiResponse<bool>> _lotePost(
    String path,
    int loteId,
    double total,
  ) async {
    try {
      final r = await _dio.post<dynamic>(
        path,
        queryParameters: {'loteId': loteId, 'total': total},
      );
      return ApiResponse.fromJson(r.data, (x) => x == true);
    } on DioException catch (e) {
      // Un fallo de red aquí deja el resultado incierto: el mensaje lo advierte.
      if (e.response == null) {
        throw ApiException(
          'No fue posible confirmar la actualización. El resultado puede ser incierto; verifique el lote antes de reintentar.',
        );
      }
      throw ApiException.desde(e);
    }
  }

  Future<ApiResponse<LoteTotales>> totalesLote(int loteId) => _get(
    '/Lote/ObtenerTotales',
    (r) => LoteTotales.fromJson(Map<String, dynamic>.from(r as Map)),
    query: {'loteId': loteId},
    error: 'No fue posible obtener los totales del lote.',
  );

  Future<ApiResponse<List<FlujoCajaTipo>>> motivosCaja(int tipo) => _get(
    '/FlujoCajaTipos/por-tipo',
    (r) => (r as List)
        .map((e) => FlujoCajaTipo.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    query: {'tipo': tipo},
    error: 'No fue posible obtener los motivos. Verifica que la API esté disponible.',
  );

  Future<ApiResponse<int>> guardarDesembolso(Map<String, dynamic> body) async {
    try {
      final r = await _dio.post<dynamic>(
        '/Desembolso/GuardarDesembolso',
        data: body,
      );
      return ApiResponse.fromJson(r.data, (x) => (x as num).toInt());
    } on DioException catch (e) {
      throw ApiException.desde(
        e,
        porDefecto: 'No fue posible guardar el desembolso.',
      );
    }
  }

  // ---------------------------------------------------------------- diario

  Future<ApiResponse<DiarioTicket>> ultimoDiarioPorLote(int loteId) => _get(
    '/Diario/lote/$loteId/ultima',
    (r) => DiarioTicket.fromJson(Map<String, dynamic>.from(r as Map)),
    error: 'No fue posible obtener el ticket.',
  );

  Future<ApiResponse<DiarioTicket>> diarioPorId(int diarioId) => _get(
    '/Diario/diario/$diarioId',
    (r) => DiarioTicket.fromJson(Map<String, dynamic>.from(r as Map)),
    error: 'No fue posible obtener el ticket.',
  );

  Future<ApiResponse<List<DiarioFila>>> buscarDiarios(
    String inicio,
    String fin,
  ) => _get(
    '/Diario/ObtenerDiarios',
    (r) => (r as List)
        .map((e) => DiarioFila.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    query: {'fechaInicio': inicio, 'fechaFin': fin},
    error: 'No fue posible obtener los diarios.',
  );

  // ------------------------------------------------- fase 4: espera / recuperar

  Future<ApiResponse<int>> guardarEspera(Map<String, dynamic> body) async {
    try {
      final r = await _dio.post<dynamic>('/FacturaEspera', data: body);
      return ApiResponse.fromJson(r.data, (x) => (x as num).toInt());
    } on DioException catch (e) {
      if (e.response == null) {
        throw ApiException(
          'No fue posible confirmar el guardado. El resultado puede ser incierto; revise el listado de facturas en espera antes de reintentar.',
        );
      }
      throw ApiException.desde(
        e,
        porDefecto: 'No fue posible guardar la factura en espera.',
      );
    }
  }

  Future<ApiResponse<List<FacturaEsperaItem>>> listarEspera() => _get(
    '/FacturaEspera',
    (r) => (r as List)
        .map(
          (e) =>
              FacturaEsperaItem.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList(),
    error: 'No fue posible obtener las facturas en espera.',
  );

  /// Destructivo: el servidor elimina el registro al devolverlo. Sin reintentos automáticos.
  Future<ApiResponse<FacturaEsperaRecuperada>> recuperarEspera(int id) async {
    try {
      final r = await _dio.post<dynamic>(
        '/FacturaEspera/$id/recuperar',
        data: <String, dynamic>{},
      );
      return ApiResponse.fromJson(
        r.data,
        (x) => FacturaEsperaRecuperada.fromJson(
          Map<String, dynamic>.from(x as Map),
        ),
      );
    } on DioException catch (e) {
      if (e.response == null) {
        throw ApiException(
          'No fue posible confirmar la recuperación. El resultado puede ser incierto; actualice el listado antes de reintentar.',
        );
      }
      if (e.response?.statusCode == 404) {
        throw ApiException(
          'La factura en espera ya fue recuperada o no existe.',
          statusCode: 404,
        );
      }
      throw ApiException.desde(
        e,
        porDefecto: 'No fue posible recuperar la factura en espera.',
      );
    }
  }

  Future<ApiResponse<bool>> descartarEspera(int id) async {
    try {
      final r = await _dio.delete<dynamic>('/FacturaEspera/$id');
      return ApiResponse.fromJson(r.data, (x) => x == true);
    } on DioException catch (e) {
      throw ApiException.desde(
        e,
        porDefecto: 'No fue posible descartar la factura en espera.',
      );
    }
  }

  Future<Pagina<TransaccionListItem>> buscarTransacciones(
    String inicio,
    String fin,
    int page,
    int size,
  ) async {
    try {
      final r = await _dio.get<dynamic>(
        '/Transaccion',
        queryParameters: {
          'fechaInicio': inicio,
          'fechaFin': fin,
          'pageNumber': page,
          'pageSize': size,
        },
      );
      return _pagina(r.data, TransaccionListItem.fromJson);
    } on DioException catch (e) {
      throw ApiException.desde(
        e,
        porDefecto: 'No fue posible obtener las transacciones.',
      );
    }
  }

  Future<ApiResponse<TransaccionRecuperada>> recuperarTransaccion(
    int id,
  ) async {
    try {
      final r = await _dio.get<dynamic>(
        '/Transaccion/recuperar',
        queryParameters: {'transaccionId': id},
      );
      return ApiResponse.fromJson(
        r.data,
        (x) =>
            TransaccionRecuperada.fromJson(Map<String, dynamic>.from(x as Map)),
      );
    } on DioException catch (e) {
      final c = e.response?.statusCode;
      if (c == 404) {
        throw ApiException(
          'La transacción no fue encontrada.',
          statusCode: 404,
        );
      }
      throw ApiException.desde(
        e,
        porDefecto: 'No fue posible recuperar la transacción.',
      );
    }
  }

  /// `data` = el artículo exige series (null si no se pudo determinar).
  Future<bool?> requiereSerie(int articuloId) async {
    try {
      final r = await _get<bool>(
        '/articulos/$articuloId/seguimiento-series',
        (x) => (x as Map)['requiereSerie'] == true,
      );
      return r.success ? r.data : null;
    } on ApiException {
      return null;
    }
  }

  Future<Cliente?> clientePorId(int id) async {
    try {
      final r = await _get<Cliente>(
        '/Clientes/$id',
        (x) => Cliente.fromJson(Map<String, dynamic>.from(x as Map)),
      );
      return r.success ? r.data : null;
    } on ApiException {
      return null;
    }
  }

  // ----------------------------------------------------------- fase 5: crédito

  Future<ApiResponse<CreditoCliente>> creditoCliente(int clienteId) => _get(
    '/clientes/$clienteId/credito',
    (r) => CreditoCliente.fromJson(Map<String, dynamic>.from(r as Map)),
    error: 'No fue posible consultar el crédito del cliente.',
  );

  Future<ApiResponse<PaginaCredito<CuentaPorCobrar>>> pendientesCredito(
    int clienteId,
    int page,
    int size,
  ) => _get(
    '/clientes/$clienteId/credito/pendientes',
    (r) {
      final m = Map<String, dynamic>.from(r as Map);
      return PaginaCredito(
        items: ((m['items'] as List?) ?? const [])
            .map(
              (e) =>
                  CuentaPorCobrar.fromJson(Map<String, dynamic>.from(e as Map)),
            )
            .toList(),
        totalPages: (m['totalPages'] as num?)?.toInt() ?? 1,
        currentPage: (m['currentPage'] as num?)?.toInt() ?? page,
      );
    },
    query: {'pageNumber': page, 'pageSize': size},
    error: 'No fue posible obtener las facturas pendientes.',
  );

  Future<ApiResponse<List<MedioPago>>> mediosPagoCobro() => _get(
    '/cobros-credito/medios-pago',
    (r) => (r as List)
        .map((e) => MedioPago.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    error: 'No fue posible obtener los medios de pago del cobro.',
  );

  Future<ApiResponse<List<MedioPago>>> mediosReintegro() => _get(
    '/devoluciones-credito/medios-reintegro',
    (r) => (r as List)
        .map((e) => MedioPago.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    error: 'No fue posible obtener los medios de reintegro.',
  );

  /// POST sin reintentos. Una respuesta con `success:false` NO lanza: devuelve [RespuestaApi] con
  /// los códigos de negocio; HTTP 4xx/5xx sí lanza [ApiException] (con `codigos`).
  Future<RespuestaApi<T>> _post<T>(
    String path,
    Object? body,
    T Function(Map<String, dynamic>) parse,
    String error,
  ) async {
    try {
      final r = await _dio.post<dynamic>(path, data: body);
      return _respuesta(r.data, parse);
    } on DioException catch (e) {
      throw ApiException.desde(e, porDefecto: error);
    }
  }

  Future<RespuestaApi<T>> _getR<T>(
    String path,
    T Function(Map<String, dynamic>) parse,
    String error,
  ) async {
    try {
      final r = await _dio.get<dynamic>(path);
      return _respuesta(r.data, parse);
    } on DioException catch (e) {
      throw ApiException.desde(e, porDefecto: error);
    }
  }

  // ------------------------------------------------------------- cotizaciones

  Future<RespuestaApi<PaginaCotizaciones>> listarCotizaciones(
    String buscar,
    String estado,
    int page,
    int size,
  ) async {
    try {
      final r = await _dio.get<dynamic>(
        '/cotizaciones',
        queryParameters: {
          'pageNumber': page,
          'pageSize': size,
          if (buscar.trim().isNotEmpty) 'buscar': buscar.trim(),
          if (estado.isNotEmpty) 'estado': estado,
        },
      );
      return _respuesta(r.data, PaginaCotizaciones.fromJson);
    } on DioException catch (e) {
      throw ApiException.desde(
        e,
        porDefecto: 'No fue posible listar las cotizaciones.',
      );
    }
  }

  Future<RespuestaApi<Cotizacion>> cotizacion(int id) => _getR(
    '/cotizaciones/$id',
    Cotizacion.fromJson,
    'No fue posible obtener la cotización.',
  );

  Future<RespuestaApi<CotizacionRecuperada>> recuperarCotizacion(int id) =>
      _getR(
        '/cotizaciones/$id/recuperar',
        CotizacionRecuperada.fromJson,
        'No fue posible recuperar la cotización.',
      );

  /// Los POST de cotizaciones nunca se reintentan automáticamente (podrían duplicar el documento).
  Future<RespuestaApi<Cotizacion>> crearCotizacion(CrearCotizacion body) =>
      _post(
        '/cotizaciones',
        body.toJson(),
        Cotizacion.fromJson,
        'No fue posible guardar la cotización.',
      );

  Future<RespuestaApi<Cotizacion>> duplicarCotizacion(int id) => _post(
    '/cotizaciones/$id/duplicar',
    null,
    Cotizacion.fromJson,
    'No fue posible duplicar la cotización.',
  );

  Future<RespuestaApi<Map<String, dynamic>>> anularCotizacion(
    int id,
    String motivo,
  ) => _post(
    '/cotizaciones/$id/anular',
    {'motivo': motivo},
    (m) => m,
    'No fue posible anular la cotización.',
  );

  Future<RespuestaApi<Cotizacion>> eliminarLineaCotizacion(
    int id,
    int renglon,
  ) => _post(
    '/cotizaciones/$id/detalles/$renglon/eliminar',
    null,
    Cotizacion.fromJson,
    'No fue posible eliminar la línea.',
  );

  Future<RespuestaApi<Map<String, dynamic>>> eliminarCotizacion(int id) =>
      _post(
        '/cotizaciones/$id/eliminar',
        null,
        (m) => m,
        'No fue posible eliminar la cotización.',
      );

  // ------------------------------------------------------------ pedidos web

  Future<RespuestaApi<PaginaPedidos>> buscarPedidosWeb(
    Map<String, dynamic> body,
  ) => _post(
    '/OrdenOnline/Buscar',
    body,
    PaginaPedidos.fromJson,
    'No fue posible buscar los pedidos web.',
  );

  Future<RespuestaApi<PedidoDetalle>> detallePedidoWeb(int id) => _getR(
    '/OrdenOnline/ObtenerDetalle/$id',
    PedidoDetalle.fromJson,
    'No fue posible obtener el detalle del pedido.',
  );

  Future<RespuestaApi<Map<String, dynamic>>> cambiarEstadoPedidoWeb(
    int id,
    int estado,
  ) => _post(
    '/OrdenOnline/CambiarEstado',
    {'ordenOnlineId': id, 'estado': estado},
    (m) => m,
    'No fue posible actualizar el estado.',
  );

  /// No lleva `solicitudId` (el backend no lo ofrece): un resultado incierto se resuelve consultando el pedido.
  Future<RespuestaApi<VentaPedidoResultado>> procesarVentaPedidoWeb(
    Map<String, dynamic> body,
  ) => _post(
    '/OrdenOnline/ProcesarVenta',
    body,
    VentaPedidoResultado.fromJson,
    'No fue posible procesar la venta.',
  );

  // --------------------------------------------------------------- seguridad

  /// Códigos del catálogo de permisos de un módulo (requiere `seguridad.administrar`).
  Future<List<String>> catalogoPermisos(String modulo) async {
    try {
      final r = await _dio.get<dynamic>(
        '/seguridad/permisos',
        queryParameters: {'modulo': modulo},
      );
      final d = r.data is Map ? (r.data as Map)['data'] : null;
      return d is List
          ? d.whereType<Map>().map((e) => '${e['codigo']}').toList()
          : const [];
    } on DioException catch (e) {
      throw ApiException.desde(
        e,
        porDefecto: 'No fue posible cargar el catálogo de permisos.',
      );
    }
  }

  /// Niveles (0-5) con acceso a un permiso. NUNCA se convierte un error en lista vacía:
  /// guardar una selección vacía revocaría todas las asignaciones reales.
  Future<List<int>> nivelesDePermiso(String codigo) async {
    try {
      final r = await _dio.get<dynamic>(
        '/seguridad/permisos/${Uri.encodeComponent(codigo)}/niveles',
      );
      final d = r.data is Map ? (r.data as Map)['data'] : null;
      final n = d is Map ? d['nivelesPermitidos'] : null;
      return n is List ? n.map((e) => (e as num).toInt()).toList() : const [];
    } on DioException catch (e) {
      throw ApiException.desde(
        e,
        porDefecto: 'No fue posible obtener los niveles de este permiso.',
      );
    }
  }

  /// Reemplaza la selección completa (204 sin cuerpo = éxito).
  Future<void> guardarNivelesDePermiso(String codigo, List<int> niveles) async {
    try {
      await _dio.put<dynamic>(
        '/seguridad/permisos/${Uri.encodeComponent(codigo)}/niveles',
        data: {'nivelesPermitidos': niveles},
      );
    } on DioException catch (e) {
      throw ApiException.desde(
        e,
        porDefecto: 'No fue posible guardar los cambios.',
      );
    }
  }

  RespuestaApi<T> _respuesta<T>(
    dynamic b,
    T Function(Map<String, dynamic>) parse,
  ) {
    if (b is! Map) {
      return const RespuestaApi(
        success: false,
        message: 'Respuesta inválida del servidor.',
      );
    }
    final d = b['data'];
    return RespuestaApi(
      success: b['success'] == true,
      message: b['message'] as String?,
      data: d is Map ? parse(Map<String, dynamic>.from(d)) : null,
      codigos: _codigos(b),
    );
  }

  Future<RespuestaApi<CobroPrevisualizacion>> previsualizarCobro(
    Map<String, dynamic> body,
  ) => _post(
    '/cobros-credito/previsualizar',
    body,
    CobroPrevisualizacion.fromJson,
    'No fue posible previsualizar el cobro.',
  );

  Future<RespuestaApi<CobroCredito>> confirmarCobro(
    Map<String, dynamic> body,
  ) => _post(
    '/cobros-credito',
    body,
    CobroCredito.fromJson,
    'No fue posible registrar el cobro.',
  );

  Future<RespuestaApi<CobroCredito>> cobroPorSolicitud(String id) => _getR(
    '/cobros-credito/solicitudes/${Uri.encodeComponent(id)}',
    CobroCredito.fromJson,
    'No fue posible consultar la solicitud.',
  );

  Future<RespuestaApi<DevolucionVentaDisponible>> devolucionDisponible(
    int ventaId,
  ) => _getR(
    '/devoluciones-credito/ventas/$ventaId/disponible',
    DevolucionVentaDisponible.fromJson,
    'No fue posible consultar la venta para devolución.',
  );

  Future<RespuestaApi<DevolucionPrevisualizacion>> previsualizarDevolucion(
    Map<String, dynamic> body,
  ) => _post(
    '/devoluciones-credito/previsualizar',
    body,
    DevolucionPrevisualizacion.fromJson,
    'No fue posible previsualizar la devolución.',
  );

  Future<RespuestaApi<DevolucionCredito>> confirmarDevolucion(
    Map<String, dynamic> body,
  ) => _post(
    '/devoluciones-credito',
    body,
    DevolucionCredito.fromJson,
    'No fue posible registrar la devolución.',
  );

  Future<RespuestaApi<DevolucionCredito>> devolucionPorSolicitud(String id) =>
      _getR(
        '/devoluciones-credito/solicitudes/${Uri.encodeComponent(id)}',
        DevolucionCredito.fromJson,
        'No fue posible consultar la solicitud.',
      );
}

/// Respuesta de negocio con los códigos de error (`errors`) del backend.
class RespuestaApi<T> {
  const RespuestaApi({
    required this.success,
    this.message,
    this.data,
    this.codigos = const [],
  });
  final bool success;
  final String? message;
  final T? data;
  final List<String> codigos;
}
