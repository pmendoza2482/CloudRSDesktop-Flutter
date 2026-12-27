import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/api_exception.dart';
import '../providers.dart';

/// Acceso a la API de seguridad (catálogo de permisos y niveles). Requiere `seguridad.administrar`.
class SeguridadRepository {
  SeguridadRepository(this._dio);
  final Dio _dio;

  /// Códigos del catálogo de permisos de un módulo.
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
}

final seguridadRepositoryProvider = Provider<SeguridadRepository>(
  (ref) => SeguridadRepository(ref.watch(dioProvider)),
);
