import 'package:dio/dio.dart';

/// Error de comunicación con la API con un mensaje listo para el usuario.
/// Conserva el mensaje de negocio del backend (`message`) cuando existe.
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.codigos = const []});

  final String message;
  final int? statusCode;

  /// Códigos de error de negocio (`errors`), p. ej. de disponibilidad.
  final List<String> codigos;

  bool get esNoAutorizado => statusCode == 401;
  bool get esSinConexion => statusCode == null;

  @override
  String toString() => message;

  factory ApiException.desde(
    Object error, {
    String porDefecto = 'No fue posible completar la operación.',
  }) {
    if (error is ApiException) return error;
    if (error is DioException) {
      final data = error.response?.data;
      String? mensaje;
      var codigos = <String>[];
      if (data is Map) {
        mensaje = data['message'] as String?;
        final e = data['errors'];
        if (e is List) {
          codigos = e.map((x) => x.toString()).toList();
        } else if (e is Map) {
          codigos = e.values
              .expand((v) => v is List ? v : [v])
              .map((x) => x.toString())
              .toList();
        }
      }
      if (error.response == null) {
        return ApiException(
          'Problema de conexión con el servidor. Verifique la red y la URL configurada.',
        );
      }
      return ApiException(
        (mensaje != null && mensaje.trim().isNotEmpty) ? mensaje : porDefecto,
        statusCode: error.response?.statusCode,
        codigos: codigos,
      );
    }
    return ApiException(porDefecto);
  }
}
