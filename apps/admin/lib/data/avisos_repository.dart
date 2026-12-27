import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Una página de avisos de una categoría (`alertas` del listado).
class PaginaAvisos {
  const PaginaAvisos({
    required this.items,
    required this.totalItems,
    required this.totalPages,
    required this.currentPage,
    this.consultadoUtc,
  });

  final List<Map<String, dynamic>> items;
  final int totalItems, totalPages, currentPage;
  final String? consultadoUtc;
}

/// `GET /Notificaciones/{categoria}` (listados del panel de Notificaciones).
class AvisosRepository {
  AvisosRepository(this._dio);
  final Dio _dio;

  Future<PaginaAvisos> listar(
    String ruta, {
    int pagina = 1,
    int tamano = 20,
    Map<String, dynamic> filtros = const {},
  }) async {
    try {
      final r = await _dio.get<dynamic>(
        '/Notificaciones/$ruta',
        queryParameters: {'pageNumber': pagina, 'pageSize': tamano, ...filtros},
      );
      final d = r.data is Map ? r.data as Map : null;
      final data = d?['data'];
      final al = data is Map ? data['alertas'] : null;
      if (d?['success'] != true || al is! Map) {
        throw ApiException('Respuesta inválida del servidor.', statusCode: 500);
      }
      int n(dynamic v, int def) => v is num ? v.toInt() : def;
      return PaginaAvisos(
        items: (al['items'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => e.cast<String, dynamic>())
            .toList(),
        totalItems: n(al['totalItems'], 0),
        totalPages: n(al['totalPages'], 1),
        currentPage: n(al['currentPage'], pagina),
        consultadoUtc: data['consultadoUtc'] as String?,
      );
    } on DioException catch (e) {
      throw ApiException.desde(e);
    }
  }
}

final avisosRepositoryProvider = Provider<AvisosRepository>(
  (ref) => AvisosRepository(ref.watch(dioProvider)),
);
