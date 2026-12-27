import 'dart:async';

import 'package:dio/dio.dart';

import 'package:cloudrs_core/network/api_client.dart';
import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/network/session.dart';

/// Resultado de /Auth/login y /Auth/refresh (mismo formato).
/// El accessToken es opaco (NO es un JWT): nunca se decodifica en el cliente.
class LoginResultado {
  const LoginResultado({required this.success, this.message, this.sesion});
  final bool success;
  final String? message;
  final Session? sesion;
}

class MisPermisos {
  const MisPermisos({required this.permisos, this.nivelSeguridad});
  final Set<String> permisos;
  final int? nivelSeguridad;
}

class AuthRepository implements SessionProvider {
  AuthRepository(this._basico);

  /// Dio SIN interceptor de sesión (login/refresh no deben pasar por él).
  final Dio _basico;

  Session? _sesion;

  final _expirada = StreamController<void>.broadcast();

  /// Emite cuando la renovación falla por credenciales (401/400): hay que reautenticar
  /// SIN perder el estado de la pantalla (p. ej. una venta en curso).
  Stream<void> get sesionExpirada => _expirada.stream;
  Future<bool>? _renovacionEnCurso;

  @override
  Session? get sesion => _sesion;

  Future<LoginResultado> login(String login, String contrasena) async {
    try {
      final res = await _basico.post<dynamic>(
        '/Auth/login',
        data: {'login': login, 'contrasena': contrasena},
      );
      return _procesar(res.data);
    } on DioException catch (e) {
      // 401/400 con cuerpo de negocio: se conserva el mensaje del backend.
      final data = e.response?.data;
      if (data is Map && data['message'] is String) {
        return LoginResultado(
          success: false,
          message: data['message'] as String,
        );
      }
      throw ApiException.desde(e, porDefecto: 'No fue posible iniciar sesión.');
    }
  }

  /// Una sola renovación en curso; las llamadas concurrentes comparten el resultado.
  @override
  Future<bool> renovar() {
    return _renovacionEnCurso ??= _renovar().whenComplete(
      () => _renovacionEnCurso = null,
    );
  }

  Future<bool> _renovar() async {
    final refresh = _sesion?.refreshToken;
    if (refresh == null || refresh.isEmpty) {
      _expirar();
      return false;
    }
    try {
      final res = await _basico.post<dynamic>(
        '/Auth/refresh',
        data: {'refreshToken': refresh},
      );
      final r = _procesar(res.data);
      if (!r.success) _expirar();
      return r.success;
    } on DioException catch (e) {
      // Solo un 401/400 invalida la sesión; un corte de red no debe desloguear al cajero.
      final code = e.response?.statusCode;
      if (code == 401 || code == 400) _expirar();
      return false;
    }
  }

  LoginResultado _procesar(dynamic json) {
    if (json is! Map) {
      return const LoginResultado(
        success: false,
        message: 'Respuesta inválida del servidor.',
      );
    }
    final ok = json['success'] == true;
    final usuario = json['usuario'];
    final token = json['accessToken'] as String?;
    if (!ok || usuario is! Map || token == null) {
      return LoginResultado(
        success: false,
        message: json['message'] as String?,
      );
    }
    final s = Session(
      accessToken: token,
      refreshToken: json['refreshToken'] as String?,
      usuario: Usuario.fromJson(Map<String, dynamic>.from(usuario)),
      sessionExpiresAt: DateTime.tryParse(
        (json['sessionExpiresAt'] as String?) ?? '',
      ),
    );
    _sesion = s;
    return LoginResultado(
      success: true,
      message: json['message'] as String?,
      sesion: s,
    );
  }

  void cerrarSesion() => _sesion = null;

  /// Restaura una sesión previa (cuando un inicio de sesión nuevo no puede usarse).
  void restaurar(Session? anterior) => _sesion = anterior;

  void _expirar() {
    _sesion = null;
    _expirada.add(null);
  }
}

/// GET /seguridad/mis-permisos
Future<MisPermisos> cargarMisPermisos(Dio dio) async {
  try {
    final res = await dio.get<dynamic>('/seguridad/mis-permisos');
    final body = res.data;
    if (body is Map && body['success'] == true && body['data'] is Map) {
      final d = body['data'] as Map;
      final lista =
          (d['permisos'] as List?)?.map((e) => e.toString()).toSet() ??
          <String>{};
      return MisPermisos(
        permisos: lista,
        nivelSeguridad: (d['nivelSeguridad'] as num?)?.toInt(),
      );
    }
    throw ApiException('No fue posible obtener los permisos del usuario.');
  } on DioException catch (e) {
    throw ApiException.desde(
      e,
      porDefecto: 'No fue posible obtener los permisos del usuario.',
    );
  }
}
