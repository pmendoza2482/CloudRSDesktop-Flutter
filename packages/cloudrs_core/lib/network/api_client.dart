import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import 'package:cloudrs_core/config/app_config.dart';
import 'package:cloudrs_core/network/session.dart';

/// Origen de la sesión actual y de su renovación (lo implementa el repositorio de auth).
abstract interface class SessionProvider {
  Session? get sesion;

  /// Intenta renovar el accessToken. `true` si hay sesión renovada.
  Future<bool> renovar();
}

/// Construye el [Dio] de la app a partir de la configuración de instalación.
///
/// Reglas portadas del `authInterceptor` web:
///  * El Bearer solo se adjunta a la API propia (nunca a hosts externos).
///  * Ante un 401 (fuera de /Auth/login|refresh) se renueva UNA vez la sesión.
///  * Solo los GET se reintentan en silencio; las escrituras (POST/PUT/PATCH/DELETE)
///    jamás se reenvían automáticamente porque podrían haberse procesado ya.
class ApiClient {
  ApiClient._(this.dio);

  final Dio dio;

  static final _authEndpoint = RegExp(
    r'/Auth/(login|refresh)(\?|$)',
    caseSensitive: false,
  );

  /// Dio sin interceptor de sesión, para login y refresh.
  static Dio crearBasico(AppConfig config) {
    final dio = Dio(
      BaseOptions(
        baseUrl: config.baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 60),
        sendTimeout: const Duration(seconds: 60),
        contentType: Headers.jsonContentType,
        // Los errores de negocio del backend (400/409/422...) traen cuerpo útil; se
        // convierten a excepción en los repositorios, no aquí.
      ),
    );
    if (config.permitirCertificadoNoConfiable) {
      final host = Uri.parse(config.baseUrl).host;
      dio.httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () =>
            HttpClient()..badCertificateCallback = (cert, h, port) => h == host,
      );
    }
    return dio;
  }

  static ApiClient crear(AppConfig config, SessionProvider sesion) {
    final dio = crearBasico(config);
    dio.interceptors.add(_SesionInterceptor(dio, sesion));
    return ApiClient._(dio);
  }
}

class _SesionInterceptor extends Interceptor {
  _SesionInterceptor(this._dio, this._sesion);

  final Dio _dio;
  final SessionProvider _sesion;

  static const _reintentado = 'sesion_reintentado';

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final token = _sesion.sesion?.accessToken;
    if (token != null && !ApiClient._authEndpoint.hasMatch(options.path)) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final req = err.requestOptions;
    final es401 = err.response?.statusCode == 401;
    if (!es401 ||
        ApiClient._authEndpoint.hasMatch(req.path) ||
        req.extra[_reintentado] == true) {
      return handler.next(err);
    }

    final renovada = await _sesion.renovar();
    // Nunca reenviar escrituras: la sesión queda renovada pero el usuario repite la acción.
    if (!renovada || req.method.toUpperCase() != 'GET') {
      return handler.next(err);
    }
    try {
      req.extra[_reintentado] = true;
      req.headers['Authorization'] = 'Bearer ${_sesion.sesion?.accessToken}';
      final res = await _dio.fetch<dynamic>(req);
      handler.resolve(res);
    } on DioException catch (e) {
      handler.next(e);
    }
  }
}
