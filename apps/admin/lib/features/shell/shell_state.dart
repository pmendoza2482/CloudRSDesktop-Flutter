import 'package:cloudrs_core/auth/auth_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/configuracion_repository.dart';
import 'permisos_admin.dart';
import 'rutas_admin.dart';

/// Pantalla actual del Administrador.
class RutaActualNotifier extends Notifier<RutaAdmin> {
  @override
  RutaAdmin build() => RutaAdmin.dashboards;

  /// Aplica los guards de la web: `administrador.acceder` + el permiso adicional de la ruta.
  /// Devuelve false (sin navegar) si falta alguno.
  bool ir(RutaAdmin ruta) {
    final auth = ref.read(authControllerProvider);
    if (!auth.tiene(PermisosAdmin.acceder)) return false;
    if (ruta.exige != null && !auth.tiene(ruta.exige!)) return false;
    state = ruta;
    return true;
  }
}

final rutaActualProvider = NotifierProvider<RutaActualNotifier, RutaAdmin>(
  RutaActualNotifier.new,
);

/// Modo seguridad (compartido por todo el menú): las opciones no navegan y el clic derecho
/// abre el panel de niveles de su permiso. Solo con `seguridad.administrar`.
class ModoSeguridadNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void alternar() {
    if (state) {
      state = false;
      return;
    }
    if (ref
        .read(authControllerProvider)
        .tiene(PermisosAdmin.seguridadAdministrar)) {
      state = true;
    }
  }

  void cerrar() => state = false;
}

final modoSeguridadProvider = NotifierProvider<ModoSeguridadNotifier, bool>(
  ModoSeguridadNotifier.new,
);

/// Configuración general (`GET /Configuracion`); null si falló. Se invalida al guardarla.
final configuracionGeneralProvider = FutureProvider<Map<String, dynamic>?>((
  ref,
) async {
  try {
    return await ref.watch(configuracionRepositoryProvider).obtener();
  } catch (_) {
    return null;
  }
});

/// Nombre de la tienda para el header. Vacío mientras carga o si falla.
final tiendaNombreProvider = Provider<String>((ref) {
  final t = ref.watch(configuracionGeneralProvider).value?['tienda'];
  return t is String ? t.trim() : '';
});

/// `Configuracion.ModulosWebActivos` (false hasta que GET /Configuracion confirme lo contrario).
final modulosWebActivosProvider = Provider<bool>(
  (ref) =>
      ref.watch(configuracionGeneralProvider).value?['modulosWebActivos'] ==
      true,
);
