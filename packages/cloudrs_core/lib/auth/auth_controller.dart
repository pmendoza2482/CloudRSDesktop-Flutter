import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/network/session.dart';
import 'package:cloudrs_core/providers.dart';
import 'package:cloudrs_core/auth/auth_repository.dart';

/// Módulo de la aplicación y permiso que exige para iniciar sesión
/// (equivale a `posGuard` / `administradorGuard` de la web). Cada app lo sobrescribe.
class AccesoModulo {
  const AccesoModulo({required this.permiso, required this.nombre});
  final String permiso;

  /// Nombre para el mensaje de error, p. ej. "el POS" o "el Administrador".
  final String nombre;
}

final accesoModuloProvider = Provider<AccesoModulo>(
  (_) => throw UnimplementedError(
    'La aplicación debe sobrescribir accesoModuloProvider.',
  ),
);

class AuthState {
  const AuthState({
    this.usuario,
    this.permisos = const {},
    this.nivelSeguridad,
    this.sesionExpirada = false,
  });

  final Usuario? usuario;
  final Set<String> permisos;
  final int? nivelSeguridad;

  /// La renovación falló: se pide reautenticar sin cerrar la pantalla actual.
  final bool sesionExpirada;

  bool get autenticado => usuario != null;
  bool tiene(String codigo) => permisos.contains(codigo);

  AuthState copyWith({bool? sesionExpirada}) => AuthState(
    usuario: usuario,
    permisos: permisos,
    nivelSeguridad: nivelSeguridad,
    sesionExpirada: sesionExpirada ?? this.sesionExpirada,
  );
}

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    final sub = ref.read(authRepositoryProvider).sesionExpirada.listen((_) {
      if (state.autenticado) state = state.copyWith(sesionExpirada: true);
    });
    ref.onDispose(sub.cancel);
    return const AuthState();
  }

  /// Inicia sesión, carga mis-permisos y exige el permiso de acceso del módulo.
  /// Devuelve null si todo salió bien o el mensaje para mostrar al usuario.
  Future<String?> iniciarSesion(String login, String contrasena) async {
    final repo = ref.read(authRepositoryProvider);
    final anterior = repo.sesion;
    try {
      final r = await repo.login(login.trim(), contrasena);
      if (!r.success || r.sesion == null) {
        return r.message ?? 'No fue posible iniciar sesión.';
      }
      final permisos = await cargarMisPermisos(ref.read(dioProvider));
      final acceso = ref.read(accesoModuloProvider);
      if (!permisos.permisos.contains(acceso.permiso)) {
        // No dejar al usuario nuevo con la sesión activa; se restaura la anterior si existía.
        repo.restaurar(anterior);
        return 'El usuario no tiene permiso para acceder a ${acceso.nombre}.';
      }
      state = AuthState(
        usuario: r.sesion!.usuario,
        permisos: permisos.permisos,
        nivelSeguridad: permisos.nivelSeguridad,
      );
      return null;
    } on ApiException catch (e) {
      repo.restaurar(anterior);
      return e.message;
    }
  }

  /// Desbloqueo (F9) o reautenticación por sesión vencida. A diferencia del login inicial,
  /// conserva la pantalla; el nuevo usuario reemplaza al anterior (sus permisos se recargan).
  Future<String?> reautenticar(String login, String contrasena) async {
    final error = await iniciarSesion(login, contrasena);
    if (error == null) state = state.copyWith(sesionExpirada: false);
    return error;
  }

  /// Vuelve a consultar mis-permisos (p. ej. tras editar niveles en modo seguridad).
  /// Un fallo de red conserva los permisos actuales.
  Future<void> refrescarPermisos() async {
    if (!state.autenticado) return;
    try {
      final p = await cargarMisPermisos(ref.read(dioProvider));
      state = AuthState(
        usuario: state.usuario,
        permisos: p.permisos,
        nivelSeguridad: p.nivelSeguridad,
        sesionExpirada: state.sesionExpirada,
      );
    } on ApiException {
      // se conservan los permisos vigentes
    }
  }

  void cerrarSesion() {
    ref.read(authRepositoryProvider).cerrarSesion();
    state = const AuthState();
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);
