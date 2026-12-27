import 'package:cloudrs_core/network/api_exception.dart';
import 'package:dio/dio.dart';

/// Página de un listado paginado del backend (`PaginatedResult<T>`).
class Pagina<T> {
  const Pagina({
    required this.items,
    required this.total,
    required this.totalPaginas,
    required this.paginaActual,
  });

  final List<T> items;
  final int total, totalPaginas, paginaActual;

  static Pagina<T> vacia<T>() =>
      Pagina<T>(items: const [], total: 0, totalPaginas: 1, paginaActual: 1);
}

bool booleano(dynamic v) => v == true || v == 1;
String texto(dynamic v) => v == null ? '' : '$v';

int entero(dynamic v, [int def = 0]) =>
    v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? def;

/// Utilidades comunes de los repositorios: sobre `ApiResponse`, mensajes de error como la web.
abstract class ApiBase {
  ApiBase(this.dio);
  final Dio dio;

  Map<String, dynamic> mapa(dynamic data, String fallo) {
    if (data is! Map) throw ApiException('Respuesta inválida del servidor.');
    if (data['success'] != true) {
      throw ApiException(
        conDetalle(data['message'] as String? ?? fallo, data['errors']),
      );
    }
    return Map<String, dynamic>.from(data);
  }

  /// Igual que la web: el mensaje del backend + el detalle de `errors` en líneas aparte.
  static String conDetalle(String base, dynamic errors) {
    final lineas = errors is List
        ? errors.map((e) => '$e').toList()
        : errors is Map
        ? errors.values
              .expand((v) => v is List ? v : [v])
              .map((e) => '$e')
              .toList()
        : <String>[];
    return lineas.isEmpty ? base : '$base\n\n${lineas.join('\n')}';
  }

  Future<T> llamar<T>(Future<T> Function() op, String porDefecto) async {
    try {
      return await op();
    } on DioException catch (e) {
      final ex = ApiException.desde(e, porDefecto: porDefecto);
      throw ApiException(
        ex.codigos.isEmpty || e.response?.statusCode == 409
            ? ex.message
            : '${ex.message}\n\n${ex.codigos.join('\n')}',
        statusCode: ex.statusCode,
        codigos: ex.codigos,
      );
    }
  }

  Future<Pagina<T>> listado<T>(
    String ruta,
    T Function(Map<String, dynamic>) fromJson, {
    required int pagina,
    required int tamano,
    String? filtro,
    Map<String, dynamic> extra = const {},
    required String fallo,
  }) => llamar(() async {
    final r = await dio.get<dynamic>(
      ruta,
      queryParameters: {
        ...extra,
        'pageNumber': pagina,
        'pageSize': tamano,
        if (filtro != null && filtro.trim().isNotEmpty) 'filtro': filtro.trim(),
      },
    );
    final m = mapa(r.data, fallo);
    final d = m['data'];
    if (d is! Map) return Pagina.vacia<T>();
    final items = (d['items'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final total = entero(d['totalItems'], items.length);
    return Pagina<T>(
      items: items,
      total: total,
      totalPaginas: entero(
        d['totalPages'],
        tamano > 0 ? (total / tamano).ceil() : 1,
      ),
      paginaActual: entero(d['currentPage'], pagina),
    );
  }, fallo);

  /// POST/PUT/DELETE que devuelve el mensaje de éxito del backend (o [ok] si no trae).
  Future<String> escribir(
    Future<Response<dynamic>> Function() op, {
    required String fallo,
    required String ok,
  }) => llamar(() async {
    final r = await op();
    final m = mapa(r.data, fallo);
    final msg = (m['message'] as String?)?.trim();
    return (msg == null || msg.isEmpty) ? ok : msg;
  }, fallo);
}
