import 'package:cloudrs_admin/features/shell/permisos_admin.dart';
import 'package:cloudrs_admin/features/shell/rutas_admin.dart';
import 'package:cloudrs_admin/features/shell/shell_state.dart';
import 'package:cloudrs_core/auth/auth_controller.dart';
import 'package:cloudrs_core/network/session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _AuthFalso extends AuthController {
  _AuthFalso(this._permisos);
  final Set<String> _permisos;

  @override
  AuthState build() => AuthState(
    usuario: const Usuario(id: 1, login: 'pm'),
    permisos: _permisos,
  );
}

ProviderContainer _contenedor(Set<String> permisos) => ProviderContainer(
  overrides: [authControllerProvider.overrideWith(() => _AuthFalso(permisos))],
);

void main() {
  test('sin administrador.acceder no se navega', () {
    final c = _contenedor({});
    addTearDown(c.dispose);
    expect(c.read(rutaActualProvider.notifier).ir(RutaAdmin.clientes), isFalse);
    expect(c.read(rutaActualProvider), RutaAdmin.dashboards);
  });

  test('con acceso navega a rutas sin permiso adicional', () {
    final c = _contenedor({PermisosAdmin.acceder});
    addTearDown(c.dispose);
    expect(c.read(rutaActualProvider.notifier).ir(RutaAdmin.clientes), isTrue);
    expect(c.read(rutaActualProvider), RutaAdmin.clientes);
  });

  test('seguridad exige seguridad.administrar además de acceder', () {
    final c = _contenedor({PermisosAdmin.acceder});
    addTearDown(c.dispose);
    expect(
      c.read(rutaActualProvider.notifier).ir(RutaAdmin.seguridadUsuarios),
      isFalse,
    );
    final c2 = _contenedor({
      PermisosAdmin.acceder,
      PermisosAdmin.seguridadAdministrar,
    });
    addTearDown(c2.dispose);
    expect(
      c2.read(rutaActualProvider.notifier).ir(RutaAdmin.seguridadUsuarios),
      isTrue,
    );
  });

  test(
    'inventario físico, cartera y cotizaciones exigen su propio permiso',
    () {
      final c = _contenedor({PermisosAdmin.acceder});
      addTearDown(c.dispose);
      final n = c.read(rutaActualProvider.notifier);
      expect(n.ir(RutaAdmin.inventarioFisico), isFalse);
      expect(n.ir(RutaAdmin.reporteCarteraCredito), isFalse);
      expect(n.ir(RutaAdmin.cotizaciones), isFalse);
    },
  );

  test('modo seguridad solo se activa con seguridad.administrar', () {
    final sin = _contenedor({PermisosAdmin.acceder});
    addTearDown(sin.dispose);
    sin.read(modoSeguridadProvider.notifier).alternar();
    expect(sin.read(modoSeguridadProvider), isFalse);

    final con = _contenedor({
      PermisosAdmin.acceder,
      PermisosAdmin.seguridadAdministrar,
    });
    addTearDown(con.dispose);
    con.read(modoSeguridadProvider.notifier).alternar();
    expect(con.read(modoSeguridadProvider), isTrue);
    con.read(modoSeguridadProvider.notifier).alternar();
    expect(con.read(modoSeguridadProvider), isFalse);
  });
}
