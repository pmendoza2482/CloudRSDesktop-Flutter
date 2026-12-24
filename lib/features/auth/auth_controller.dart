import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/network/session.dart';
import '../../core/providers.dart';
import 'auth_repository.dart';

/// Permiso necesario para entrar al POS (equivale al `posGuard` de la web).
const permisoPosAcceder = 'pos.acceder';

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

  /// Inicia sesión, carga mis-permisos y exige `pos.acceder`.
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
      if (!permisos.permisos.contains(permisoPosAcceder)) {
        // No dejar al usuario nuevo con la sesión activa; se restaura la anterior si existía.
        repo.restaurar(anterior);
        return 'El usuario no tiene permiso para acceder al POS.';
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

final authControllerProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);
