import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/network/api_response.dart';
import 'package:cloudrs_core/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class EtiquetaPersonalizada {
  const EtiquetaPersonalizada({
    required this.id,
    required this.clave,
    required this.valor,
  });
  final int id;
  final String clave, valor;
}

/// `GET/POST /Configuracion` y `/EtiquetaPersonalizada`. La configuración viaja como mapa para
/// reenviar al guardar los campos que esta pantalla no edita (id, tiendaId, formaPagoIdCambio…).
class ConfiguracionRepository {
  ConfiguracionRepository(this._dio);
  final Dio _dio;

  Future<Map<String, dynamic>> obtener() async {
    try {
      final r = await _dio.get<dynamic>('/Configuracion');
      final res = ApiResponse<Map<String, dynamic>>.fromJson(
        r.data,
        (d) => Map<String, dynamic>.from(d as Map),
      );
      if (!res.success || res.data == null) {
        throw ApiException(
          res.message ?? 'No fue posible obtener la configuración.',
        );
      }
      return res.data!;
    } on DioException catch (e) {
      throw ApiException.desde(
        e,
        porDefecto: 'Ocurrió un error al obtener la configuración.',
      );
    }
  }

  /// Devuelve (mensaje, datos guardados).
  Future<(String, Map<String, dynamic>?)> guardar(
    Map<String, dynamic> dto,
  ) async {
    try {
      final r = await _dio.post<dynamic>('/Configuracion', data: dto);
      final res = ApiResponse<Map<String, dynamic>>.fromJson(
        r.data,
        (d) => Map<String, dynamic>.from(d as Map),
      );
      if (!res.success) {
        throw ApiException(
          res.message ?? 'No fue posible guardar la configuración.',
        );
      }
      return (res.message ?? 'Configuración guardada correctamente.', res.data);
    } on DioException catch (e) {
      throw ApiException.desde(
        e,
        porDefecto: 'Ocurrió un error al guardar la configuración.',
      );
    }
  }

  Future<List<EtiquetaPersonalizada>> etiquetas(String tipo) async {
    try {
      final r = await _dio.get<dynamic>('/EtiquetaPersonalizada/$tipo');
      final res = ApiResponse<List<EtiquetaPersonalizada>>.fromJson(
        r.data,
        (d) => (d as List)
            .whereType<Map>()
            .map(
              (e) => EtiquetaPersonalizada(
                id: (e['id'] as num?)?.toInt() ?? 0,
                clave: '${e['clave'] ?? ''}',
                valor: '${e['valor'] ?? ''}',
              ),
            )
            .toList(),
      );
      if (!res.success) {
        throw ApiException(
          res.message ?? 'No fue posible obtener las etiquetas.',
        );
      }
      return res.data ?? const [];
    } on DioException catch (e) {
      throw ApiException.desde(
        e,
        porDefecto: 'No fue posible obtener las etiquetas.',
      );
    }
  }

  Future<void> actualizarEtiqueta(
    int id,
    String valor,
    String modificadoPor,
  ) async {
    try {
      final r = await _dio.put<dynamic>(
        '/EtiquetaPersonalizada',
        data: {'id': id, 'valor': valor, 'modificadoPor': modificadoPor},
      );
      if (r.data is Map && (r.data as Map)['success'] == false) {
        throw ApiException('No fue posible guardar las etiquetas.');
      }
    } on DioException catch (e) {
      throw ApiException.desde(
        e,
        porDefecto: 'No fue posible guardar las etiquetas.',
      );
    }
  }
}

final configuracionRepositoryProvider = Provider<ConfiguracionRepository>(
  (ref) => ConfiguracionRepository(ref.watch(dioProvider)),
);
