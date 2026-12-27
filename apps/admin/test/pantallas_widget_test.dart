import 'dart:convert';
import 'dart:typed_data';

import 'package:cloudrs_admin/features/configuracion/configuracion_page.dart';
import 'package:cloudrs_admin/features/dashboard/dashboard_page.dart';
import 'package:cloudrs_admin/features/shell/admin_shell.dart';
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
    permisos: {PermisosAdmin.acceder, PermisosAdmin.cotizacionesConsultar},
  );
}

/// Responde por ruta con JSON fijo y registra las peticiones.
class _Adaptador implements HttpClientAdapter {
  final llamadas = <String>[];
  final cuerpos = <String, dynamic>{};

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? s,
    Future<void>? c,
  ) async {
    llamadas.add('${o.method} ${o.path}');
    cuerpos['${o.method} ${o.path}'] = o.data;
    Object data;
    var status = 200;
    switch (o.path) {
      case '/Configuracion':
        data = o.method == 'POST'
            ? {'success': true, 'message': 'Guardado', 'data': o.data}
            : {
                'success': true,
                'data': {
                  'id': 1,
                  'tiendaId': 2,
                  'tienda': 'BITIACHESS',
                  'direccion1': 'COLONIA SAN CARLOS',
                  'municipio': 'SAN PEDRO SULA',
                  'formaPagoIdporDefecto': 1,
                  'formaPagoIdCambioPorDefecto': 9,
                  'metodoActualizacionDeCosto': 1,
                  'diasExpiracionPedidos': 7,
                  'modulosWebActivos': true,
                  'venderSinInventario': true,
                },
              };
      case '/Reportes/ventas/dashboard':
        data = {
          'success': true,
          'data': {
            'periodoActual': {'desde': '2026-12-01', 'hasta': '2026-12-23'},
            'periodoAnterior': {'desde': '2026-11-01', 'hasta': '2026-11-23'},
            'periodoActualEnCurso': true,
            'actual': {
              'ventaNeta': 12524.35,
              'ticketsVenta': 12,
              'ticketPromedio': 1043.7,
            },
            'variaciones': {
              'ventaNetaPorcentaje': 12.5,
              'ticketsVentaPorcentaje': -3.0,
              'ticketPromedioPorcentaje': null,
            },
            'serieActual': [
              {
                'desde': '2026-12-01',
                'valores': {'ventaNeta': 100},
              },
              {
                'desde': '2026-12-02',
                'valores': {'ventaNeta': 300},
              },
              {
                'desde': '2026-12-03',
                'valores': {'ventaNeta': 200},
              },
            ],
            'serieAnterior': [
              {
                'desde': '2026-11-01',
                'valores': {'ventaNeta': 150},
              },
              {
                'desde': '2026-11-02',
                'valores': {'ventaNeta': 120},
              },
            ],
            'departamentos': [
              {
                'departamentoId': 1,
                'departamento': 'Juegos',
                'esOtros': false,
                'valores': {'ventaNeta': 9000},
              },
              {
                'departamentoId': null,
                'departamento': 'Otros',
                'esOtros': true,
                'valores': {'ventaNeta': 100},
              },
            ],
          },
        };
      case '/Notificaciones/cotizaciones-por-vencer/resumen':
        status = 403;
        data = {'success': false, 'message': 'sin permiso'};
      case '/Notificaciones/compras-pendientes/resumen':
        data = {
          'success': true,
          'data': {'totalAlertas': 4},
        };
      case '/Notificaciones/reposicion/resumen':
        data = {
          'success': true,
          'data': {'totalAlertas': 0},
        };
      case '/EtiquetaPersonalizada/A':
        data = {
          'success': true,
          'data': [
            {
              'id': 5,
              'tipo': 'A',
              'clave': 'SUBDESCRIPCION1_LABEL',
              'valor': 'Marca',
            },
          ],
        };
      default:
        status = 404;
        data = {'success': false};
    }
    return ResponseBody.fromString(
      jsonEncode(data),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Future<_Adaptador> _montar(WidgetTester t, Widget pagina) async {
  t.view.physicalSize = const Size(1500, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final adaptador = _Adaptador();
  final dio = Dio(BaseOptions(baseUrl: 'http://x'))
    ..httpClientAdapter = adaptador;
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(_AuthFalso.new),
        dioProvider.overrideWithValue(dio),
      ],
      child: MaterialApp(
        theme: construirTema(),
        home: Scaffold(body: pagina),
      ),
    ),
  );
  await t.pumpAndSettle();
  return adaptador;
}

void main() {
  shellTests();
  testWidgets('Dashboard muestra bienvenida, avisos y ventas del periodo', (
    t,
  ) async {
    final a = await _montar(t, const DashboardPage());
    expect(find.text('Bienvenido, Pedro Mendoza'), findsOneWidget);
    expect(find.text('L 12,524.35'), findsOneWidget);
    expect(find.text('+12.5%'), findsOneWidget);
    expect(find.text('No comparable'), findsOneWidget);
    expect(find.text('Juegos'), findsOneWidget);
    // Compras = 4 con alerta; Reposición = 0 sin pendientes
    expect(find.text('Compras por recibir'), findsOneWidget);
    expect(find.text('Sin pendientes'), findsWidgets);
    // 403 en cotizaciones: la categoría no se muestra
    expect(find.text('Cotizaciones por vencer'), findsNothing);
    // Módulos web activos (config) → aparecen sus tarjetas
    expect(find.text('Pedidos web nuevos'), findsOneWidget);
    expect(a.llamadas, contains('POST /Reportes/ventas/dashboard'));
    final body = a.cuerpos['POST /Reportes/ventas/dashboard'] as Map;
    expect(body['granularidad'], 'Dia');
  });

  testWidgets('Dashboard: cambiar de periodo vuelve a consultar', (t) async {
    final a = await _montar(t, const DashboardPage());
    final antes = a.llamadas
        .where((l) => l == 'POST /Reportes/ventas/dashboard')
        .length;
    await t.tap(find.text('Hoy'));
    await t.pumpAndSettle();
    expect(
      a.llamadas.where((l) => l == 'POST /Reportes/ventas/dashboard').length,
      antes + 1,
    );
  });

  testWidgets(
    'Configuración carga datos y guarda conservando campos no editados',
    (t) async {
      final a = await _montar(t, const ConfiguracionPage());
      expect(find.text('Configuración'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'BITIACHESS'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'Marca'), findsOneWidget);

      await t.scrollUntilVisible(
        find.text('Guardar cambios'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await t.tap(find.text('Guardar cambios'));
      await t.pumpAndSettle();
      // diálogo de confirmación
      expect(
        find.text('Vas a guardar la configuración, ¿Deseas continuar?'),
        findsOneWidget,
      );
      await t.tap(find.text('Guardar').last);
      await t.pumpAndSettle();

      final dto = a.cuerpos['POST /Configuracion'] as Map;
      expect(dto['tienda'], 'BITIACHESS');
      expect(
        dto['formaPagoIdCambioPorDefecto'],
        9,
        reason: 'campo no editable debe conservarse',
      );
      expect(dto['id'], 1);
      expect(dto['diasExpiracionPedidos'], 7);
      expect(dto['modulosWebActivos'], true);
      expect(dto['metodoActualizacionDeCosto'], 1);
    },
  );

  testWidgets('Configuración valida días de vigencia y tienda obligatoria', (
    t,
  ) async {
    final a = await _montar(t, const ConfiguracionPage());
    await t.enterText(find.widgetWithText(TextFormField, 'BITIACHESS'), '');
    await t.scrollUntilVisible(
      find.text('Guardar cambios'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await t.tap(find.text('Guardar cambios'));
    await t.pumpAndSettle();
    expect(find.text('Este campo es obligatorio.'), findsOneWidget);
    expect(a.llamadas.contains('POST /Configuracion'), isFalse);
  });
}

class _AuthSeguridad extends AuthController {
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
}

void shellTests() {
  testWidgets(
    'Shell a ancho mínimo (1100) sin desbordes; navega a Configuración',
    (t) async {
      t.view.physicalSize = const Size(1100, 700);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final dio = Dio(BaseOptions(baseUrl: 'http://x'))
        ..httpClientAdapter = _Adaptador();
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_AuthSeguridad.new),
            dioProvider.overrideWithValue(dio),
          ],
          child: MaterialApp(theme: construirTema(), home: const AdminShell()),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.text('Seguridad'),
        findsOneWidget,
      ); // visible con seguridad.administrar
      expect(find.text('Bienvenido, Pedro Mendoza'), findsOneWidget);
      await t.tap(find.text('Configuración'));
      await t.pumpAndSettle();
      expect(
        find.text('Datos generales de la tienda y parámetros de la aplicación'),
        findsOneWidget,
      );
      // Menú desplegable
      await t.tap(find.text('Bases de datos'));
      await t.pumpAndSettle();
      expect(find.text('Terminales'), findsOneWidget);
    },
  );
}
