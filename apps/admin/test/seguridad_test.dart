import 'dart:convert';
import 'dart:typed_data';

import 'package:cloudrs_admin/data/seguridad_admin_repository.dart';
import 'package:cloudrs_admin/features/seguridad/permisos_nivel_page.dart';
import 'package:cloudrs_admin/features/seguridad/usuarios_page.dart';
import 'package:cloudrs_admin/features/shell/permisos_admin.dart';
import 'package:cloudrs_core/auth/auth_controller.dart';
import 'package:cloudrs_core/network/session.dart';
import 'package:cloudrs_core/providers.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _AuthFalso extends AuthController {
  @override
  AuthState build() => AuthState(
    usuario: const Usuario(
      id: 1,
      login: 'pm',
      nombres: 'Pedro',
      apellidos: 'Mendoza',
    ),
    permisos: {PermisosAdmin.acceder, PermisosAdmin.seguridadAdministrar},
  );

  @override
  Future<void> refrescarPermisos() async {}
}

class _Adaptador implements HttpClientAdapter {
  _Adaptador(this.responder);
  final ({int status, Object? data}) Function(RequestOptions o) responder;
  final llamadas = <RequestOptions>[];

  RequestOptions? ultima(String metodo, String ruta) {
    for (final o in llamadas.reversed) {
      if (o.method == metodo && o.path == ruta) return o;
    }
    return null;
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? s,
    Future<void>? c,
  ) async {
    llamadas.add(o);
    final r = responder(o);
    if (r.data == null) return ResponseBody.fromString('', r.status);
    return ResponseBody.fromString(
      jsonEncode(r.data),
      r.status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Dio _dio(_Adaptador a) =>
    Dio(BaseOptions(baseUrl: 'http://x'))..httpClientAdapter = a;
Finder get _campos =>
    find.descendant(of: find.byType(Dialog), matching: find.byType(TextField));

Future<void> _montar(WidgetTester t, _Adaptador a, Widget pagina) async {
  t.view.physicalSize = const Size(1500, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(_AuthFalso.new),
        dioProvider.overrideWithValue(_dio(a)),
      ],
      child: MaterialApp(
        theme: construirTema(),
        home: Scaffold(body: pagina),
      ),
    ),
  );
  await t.pumpAndSettle();
}

final _niveles = {
  'success': true,
  'data': [
    {'nivel': 0, 'nombre': 'Administrador'},
    {'nivel': 1, 'nombre': 'Gerente'},
  ],
};

void main() {
  group('SeguridadAdminRepository', () {
    test(
      'mensajeError: message + errors, ValidationProblemDetails y por defecto',
      () async {
        DioException e(int status, Object? body) => DioException(
          requestOptions: RequestOptions(path: '/x'),
          response: Response(
            requestOptions: RequestOptions(path: '/x'),
            statusCode: status,
            data: body,
          ),
        );
        expect(
          SeguridadAdminRepository.mensajeError(
            e(409, {
              'message': 'Último admin',
              'errors': ['a'],
            }),
          ),
          'Último admin\n\na',
        );
        expect(
          SeguridadAdminRepository.mensajeError(
            e(400, {
              'title': 'Inválido',
              'errors': {
                'Login': ['Muy largo'],
              },
            }),
          ),
          'Muy largo',
        );
        expect(
          SeguridadAdminRepository.mensajeError(
            e(403, null),
            defaults: {403: 'Sin permiso'},
          ),
          'Sin permiso',
        );
        expect(
          SeguridadAdminRepository.mensajeError(
            DioException(requestOptions: RequestOptions(path: '/x')),
          ),
          contains('conexión'),
        );
      },
    );
  });

  testWidgets(
    'Usuarios: lista con nombre de nivel y crea validando contraseñas',
    (t) async {
      final a = _Adaptador((o) {
        if (o.path == '/seguridad/niveles') {
          return (status: 200, data: _niveles);
        }
        if (o.path == '/usuarios' && o.method == 'GET') {
          return (
            status: 200,
            data: {
              'success': true,
              'data': {
                'items': [
                  {
                    'id': 1,
                    'login': 'pm',
                    'nombres': 'Pedro',
                    'apellidos': 'Mendoza',
                    'telefono': null,
                    'nivelSeguridad': 0,
                  },
                ],
                'totalItems': 1,
                'totalPages': 1,
                'currentPage': 1,
              },
            },
          );
        }
        return (status: 200, data: {'success': true, 'data': 9});
      });
      await _montar(t, a, const UsuariosPage());
      expect(find.text('Administrador'), findsOneWidget);

      await t.tap(find.text('Nuevo usuario'));
      await t.pumpAndSettle();
      await t.enterText(_campos.at(0), 'ana');
      await t.enterText(_campos.at(2), 'Ana');
      await t.enterText(_campos.at(3), 'López');
      await t.enterText(_campos.at(4), 'secreto');
      await t.enterText(_campos.at(5), 'otra');
      await t.pumpAndSettle();
      expect(find.text('Las contraseñas no coinciden'), findsOneWidget);
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(a.ultima('POST', '/usuarios'), isNull);

      await t.enterText(_campos.at(5), 'secreto');
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(a.ultima('POST', '/usuarios'), isNull, reason: 'falta el nivel');

      await t.tap(find.byType(DropdownButtonFormField<int>));
      await t.pumpAndSettle();
      await t.tap(find.text('Gerente').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(a.ultima('POST', '/usuarios')!.data, {
        'login': 'ana',
        'nombres': 'Ana',
        'apellidos': 'López',
        'contrasena': 'secreto',
        'telefono': null,
        'nivelSeguridad': 1,
      });
    },
  );

  testWidgets('Usuarios: editar guarda datos (4 campos) y nivel por separado', (
    t,
  ) async {
    final a = _Adaptador((o) {
      if (o.path == '/seguridad/niveles') return (status: 200, data: _niveles);
      if (o.method == 'PUT') return (status: 204, data: null);
      final u = {
        'id': 5,
        'login': 'ana',
        'nombres': 'Ana',
        'apellidos': 'López',
        'telefono': '9999',
        'nivelSeguridad': 1,
      };
      if (o.path == '/usuarios/5') {
        return (status: 200, data: {'success': true, 'data': u});
      }
      return (
        status: 200,
        data: {
          'success': true,
          'data': {
            'items': [u],
            'totalItems': 1,
            'totalPages': 1,
            'currentPage': 1,
          },
        },
      );
    });
    await _montar(t, a, const UsuariosPage());
    await t.tap(find.text('ana'));
    await t.pumpAndSettle();
    await t.tap(find.text('Propiedades'));
    await t.pumpAndSettle();
    expect(find.text('Propiedades del usuario'), findsOneWidget);

    await t.enterText(_campos.at(2), 'Anita');
    await t.tap(find.text('Guardar datos'));
    await t.pumpAndSettle();
    expect(a.ultima('PUT', '/usuarios/5')!.data, {
      'login': 'ana',
      'nombres': 'Anita',
      'apellidos': 'López',
      'telefono': '9999',
    });

    await t.tap(find.byType(DropdownButtonFormField<int>));
    await t.pumpAndSettle();
    await t.tap(find.text('Administrador').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Guardar nivel'));
    await t.pumpAndSettle();
    expect(a.ultima('PUT', '/usuarios/5/nivel-seguridad')!.data, {
      'nivelSeguridad': 0,
    });

    // Al cerrar tras haber guardado, la lista se recarga
    final antes = a.llamadas
        .where((o) => o.path == '/usuarios' && o.method == 'GET')
        .length;
    await t.tap(find.text('Cerrar'));
    await t.pumpAndSettle();
    expect(
      a.llamadas
          .where((o) => o.path == '/usuarios' && o.method == 'GET')
          .length,
      antes + 1,
    );
  });

  testWidgets(
    'Permisos por nivel: nivel 0 bloquea obligatorios y guarda todo lo marcado aunque el filtro lo oculte',
    (t) async {
      final a = _Adaptador((o) {
        switch (o.path) {
          case '/seguridad/niveles':
            return (status: 200, data: _niveles);
          case '/seguridad/permisos':
            return (
              status: 200,
              data: {
                'success': true,
                'data': [
                  {
                    'codigo': 'administrador.acceder',
                    'nombre': 'Acceder',
                    'modulo': 'Admin',
                  },
                  {'codigo': 'seguridad.administrar', 'modulo': 'Seguridad'},
                  {
                    'codigo': 'impuestos.crear',
                    'nombre': 'Crear impuestos',
                    'modulo': 'Catálogos',
                  },
                  {
                    'codigo': 'viejo.permiso',
                    'modulo': 'Catálogos',
                    'activo': false,
                  },
                ],
              },
            );
          case '/seguridad/niveles/0/permisos':
            if (o.method == 'PUT') return (status: 204, data: null);
            return (
              status: 200,
              data: {
                'success': true,
                'data': {
                  'nivel': 0,
                  'permisos': ['seguridad.administrar'],
                },
              },
            );
        }
        return (status: 404, data: {'success': false});
      });
      await _montar(t, a, const PermisosNivelPage());
      await t.tap(find.text('Administrador'));
      await t.pumpAndSettle();
      expect(find.text('Obligatorio en nivel 0'), findsNWidgets(2));
      expect(find.text('Inactivo'), findsOneWidget);

      // Marca impuestos.crear y filtra de modo que quede oculto
      await t.tap(find.textContaining('Crear impuestos'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'seguridad');
      await t.pumpAndSettle();
      expect(find.textContaining('Crear impuestos'), findsNothing);

      await t.tap(find.text('Guardar cambios'));
      await t.pumpAndSettle();
      expect(
        find.textContaining('Vas a reemplazar los permisos de "Administrador"'),
        findsOneWidget,
      );
      await t.tap(find.text('Guardar').last);
      await t.pumpAndSettle();
      final enviados =
          ((a.ultima('PUT', '/seguridad/niveles/0/permisos')!.data
                      as Map)['permisos']
                  as List)
              .toSet();
      expect(enviados, {
        'administrador.acceder',
        'seguridad.administrar',
        'impuestos.crear',
      });
    },
  );

  testWidgets(
    'Permisos por nivel: un 409 al guardar muestra el mensaje del servidor y conserva la selección',
    (t) async {
      final a = _Adaptador((o) {
        if (o.path == '/seguridad/niveles') {
          return (status: 200, data: _niveles);
        }
        if (o.path == '/seguridad/permisos') {
          return (
            status: 200,
            data: {
              'success': true,
              'data': [
                {
                  'codigo': 'impuestos.crear',
                  'nombre': 'Crear impuestos',
                  'modulo': 'X',
                },
              ],
            },
          );
        }
        if (o.method == 'PUT') {
          return (
            status: 409,
            data: {
              'success': false,
              'message': 'Se perdería el último administrador',
            },
          );
        }
        return (
          status: 200,
          data: {
            'success': true,
            'data': ['impuestos.crear'],
          },
        );
      });
      await _montar(t, a, const PermisosNivelPage());
      await t.tap(find.text('Gerente'));
      await t.pumpAndSettle();
      await t.tap(find.textContaining('Crear impuestos')); // desmarca
      await t.pumpAndSettle();
      await t.tap(find.text('Guardar cambios'));
      await t.pumpAndSettle();
      await t.tap(find.text('Guardar').last);
      await t.pumpAndSettle();
      expect(find.text('Se perdería el último administrador'), findsOneWidget);
      expect(tester(t).value, isFalse);
    },
  );
}

ValueNotifier<bool> tester(WidgetTester t) => ValueNotifier(
  t.widget<Checkbox>(find.byType(Checkbox).first).value ?? false,
);
