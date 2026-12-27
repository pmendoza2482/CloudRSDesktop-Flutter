import 'dart:convert';
import 'dart:typed_data';

import 'package:cloudrs_admin/data/personas_repository.dart';
import 'package:cloudrs_admin/features/personas/clientes_page.dart';
import 'package:cloudrs_admin/features/personas/proveedores_page.dart';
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
    permisos: {
      PermisosAdmin.acceder,
      PermisosAdmin.creditoConsultar,
      PermisosAdmin.creditoConfigurar,
    },
  );
}

class _Adaptador implements HttpClientAdapter {
  _Adaptador(this.responder);
  final ({int status, Object data}) Function(RequestOptions o) responder;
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

Map<String, dynamic> _pag(List<Map<String, dynamic>> items) => {
  'success': true,
  'data': {
    'items': items,
    'totalItems': items.length,
    'totalPages': 1,
    'currentPage': 1,
  },
};

Finder get _campos =>
    find.descendant(of: find.byType(Dialog), matching: find.byType(TextField));

Future<void> _montar(WidgetTester t, _Adaptador a, Widget pagina) async {
  t.view.physicalSize = const Size(1500, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final dio = Dio(BaseOptions(baseUrl: 'http://x'))..httpClientAdapter = a;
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
}

const _cliente = {
  'id': 7,
  'numeroCuenta': 'C-001',
  'nombres': 'Ana',
  'apellidos': 'López',
  'empleado': false,
  'telefono': '9999',
  'correoElectronico': null,
  'direccion': null,
  'ciudad': 'SPS',
  'pais': null,
  'notas': null,
  'ventasTotales': 1500.5,
  'comprasTotales': 3,
  'totalAhorros': 10,
  'textoPersonalizado1': 'VIP',
  'numeroPersonalizado2': 4,
  'fechaPersonalizada1': '2026-03-05T00:00:00',
};

_Respuesta _r(Object d, [int s = 200]) => (status: s, data: d);
typedef _Respuesta = ({int status, Object data});

void main() {
  testWidgets(
    'Clientes: lista (acepta items en la raíz) y edita conservando campos personalizados y versión de crédito',
    (t) async {
      final a = _Adaptador((o) {
        switch (o.path) {
          case '/Clientes/ObtenerClientes':
            return _r({
              'items': [
                {
                  'id': 7,
                  'numeroCuenta': 'C-001',
                  'nombres': 'Ana',
                  'apellidos': 'López',
                  'telefono': '9999',
                },
              ],
              'totalCount': 1,
            });
          case '/Clientes/7':
            return o.method == 'PUT'
                ? _r({'success': true, 'message': 'Actualizado'})
                : _r({'success': true, 'data': _cliente});
          case '/Clientes/7/credito':
            return _r({
              'success': true,
              'data': {
                'clienteId': 7,
                'creditoHabilitado': true,
                'limiteCredito': 5000,
                'diasCredito': 30,
                'balanceCredito': 1200,
                'version': 4,
                'disponible': 3800,
              },
            });
          case '/Clientes/7/credito/pendientes':
            return _r(
              _pag([
                {
                  'id': 1,
                  'transaccionId': 88,
                  'fechaVencimiento': '2026-12-30T00:00:00',
                  'importeOriginal': 2000,
                  'saldoPendiente': 1200,
                },
              ]),
            );
          case '/Clientes/7/credito/cobros':
            return _r(
              _pag([
                {
                  'id': 5,
                  'fechaUtc': '2026-12-01T16:00:00Z',
                  'total': 300,
                  'estado': 'Anulado',
                },
              ]),
            );
        }
        return _r({'success': false}, 404);
      });
      await _montar(t, a, const ClientesPage());
      expect(find.text('C-001'), findsOneWidget);
      await t.tap(find.text('C-001'));
      await t.pumpAndSettle();
      await t.tap(find.text('Propiedades'));
      await t.pumpAndSettle();
      expect(find.text('Propiedades del cliente'), findsOneWidget);
      expect(find.text('L 1,500.50'), findsOneWidget);

      // Pestaña Crédito: configuración + listados
      await t.tap(find.text('Crédito'));
      await t.pumpAndSettle();
      expect(find.text('L 3,800.00'), findsOneWidget);
      expect(find.text('88'), findsOneWidget);
      expect(find.text('Anulado'), findsOneWidget);
      expect(find.text('01/12/2026 10:00'), findsOneWidget, reason: 'UTC-6');

      // Cambia el límite y guarda
      final limite = find.widgetWithText(TextField, '5000.0');
      await t.enterText(limite, '6000');
      await t.tap(find.text('Actualizar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Actualizar').last);
      await t.pumpAndSettle();
      final b = a.ultima('PUT', '/Clientes/7')!.data as Map;
      expect(b['id'], 7);
      expect(b['limiteCredito'], 6000.0);
      expect(b['creditoVersion'], 4);
      expect(b['creditoHabilitado'], true);
      expect(b['textoPersonalizado1'], 'VIP');
      expect(b['numeroPersonalizado2'], 4.0);
      expect(b['fechaPersonalizada1'], '2026-03-05');
      expect(b['modificadoPor'], 'Pedro Mendoza');
    },
  );

  testWidgets(
    'Clientes: validación del crédito lleva a la pestaña Crédito y no envía',
    (t) async {
      final a = _Adaptador(
        (o) => o.path == '/Clientes/ObtenerClientes'
            ? _r(_pag([]))
            : _r({'success': true, 'data': 1}),
      );
      await _montar(t, a, const ClientesPage());
      await t.tap(find.text('Nuevo cliente'));
      await t.pumpAndSettle();
      await t.tap(find.text('Crédito'));
      await t.pumpAndSettle();
      await t.tap(find.text('Crédito habilitado'));
      await t.pumpAndSettle();
      await t.tap(find.text('Guardar')); // límite 0 con crédito habilitado
      await t.pumpAndSettle();
      expect(
        find.text(
          'Para habilitar el crédito, el límite debe ser mayor que cero.',
        ),
        findsOneWidget,
      );
      expect(a.ultima('POST', '/Clientes'), isNull);

      await t.enterText(_campos.at(0), '1000');
      await t.tap(find.text('General'));
      await t.pumpAndSettle();
      await t.enterText(_campos.at(1), 'Nuevo');
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Guardar').last);
      await t.pumpAndSettle();
      final b = a.ultima('POST', '/Clientes')!.data as Map;
      expect(b['nombres'], 'Nuevo');
      expect(b['limiteCredito'], 1000.0);
      expect(b['creditoHabilitado'], true);
      expect(b.containsKey('creditoVersion'), isFalse);
    },
  );

  testWidgets(
    'Clientes: 409 al actualizar con crédito muestra el conflicto en la pestaña Crédito',
    (t) async {
      final a = _Adaptador((o) {
        switch (o.path) {
          case '/Clientes/ObtenerClientes':
            return _r(
              _pag([
                {
                  'id': 7,
                  'numeroCuenta': 'C-001',
                  'nombres': 'Ana',
                  'apellidos': 'López',
                  'telefono': '9',
                },
              ]),
            );
          case '/Clientes/7':
            return o.method == 'PUT'
                ? _r({'success': false, 'message': 'Conflicto'}, 409)
                : _r({'success': true, 'data': _cliente});
          case '/Clientes/7/credito':
            return _r({
              'success': true,
              'data': {
                'creditoHabilitado': false,
                'limiteCredito': 0,
                'diasCredito': 30,
                'balanceCredito': 0,
                'version': 1,
                'disponible': 0,
              },
            });
        }
        return _r(_pag([]));
      });
      await _montar(t, a, const ClientesPage());
      await t.tap(find.text('C-001'));
      await t.pumpAndSettle();
      await t.tap(find.text('Propiedades'));
      await t.pumpAndSettle();
      await t.tap(find.text('Crédito'));
      await t.pumpAndSettle();
      await t.tap(find.text('Actualizar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Actualizar').last);
      await t.pumpAndSettle();
      expect(
        find.textContaining(
          'Otro usuario modificó la configuración de crédito',
        ),
        findsOneWidget,
      );
      expect(find.text('Recargar'), findsOneWidget);
    },
  );

  testWidgets(
    'Proveedores: edita con 15 campos personalizados y consulta artículos',
    (t) async {
      final a = _Adaptador((o) {
        switch (o.path) {
          case '/Proveedores':
            return _r(
              _pag([
                {
                  'id': 3,
                  'nombres': 'Acme',
                  'apellidos': '',
                  'telefono': '2222',
                  'ciudad': 'SPS',
                  'pais': 'HN',
                },
              ]),
            );
          case '/Proveedores/3':
            return o.method == 'PUT'
                ? _r({'success': true, 'message': 'ok'})
                : _r({
                    'success': true,
                    'data': {
                      'id': 3,
                      'razonSocial': true,
                      'nombres': 'Acme',
                      'contacto': 'Luis',
                      'textoPersonalizado3': 'x',
                    },
                  });
          case '/Proveedores/3/articulos':
            return _r(
              _pag([
                {
                  'id': 1,
                  'articuloId': 9,
                  'codigo': 'A-1',
                  'descripcion': 'Mesa',
                  'impuesto': 15,
                  'costo': 250,
                },
              ]),
            );
          case '/EtiquetaPersonalizada/P':
            return _r({
              'success': true,
              'data': [
                {
                  'id': 1,
                  'clave': 'TEXTOPERSONALIZADO1_LABEL',
                  'valor': 'Marca',
                },
              ],
            });
        }
        return _r({'success': false}, 404);
      });
      await _montar(t, a, const ProveedoresPage());
      await t.tap(find.text('Acme'));
      await t.pumpAndSettle();
      await t.tap(find.text('Propiedades'));
      await t.pumpAndSettle();

      await t.tap(find.text('Artículos'));
      await t.pumpAndSettle();
      expect(find.text('Mesa'), findsOneWidget);
      expect(find.text('L 250.00'), findsOneWidget);

      await t.tap(find.text('Adicional'));
      await t.pumpAndSettle();
      expect(
        find.text('Marca'),
        findsOneWidget,
        reason: 'etiqueta personalizada',
      );
      expect(find.text('Texto personalizado 2'), findsOneWidget);

      await t.tap(find.text('Actualizar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Actualizar').last);
      await t.pumpAndSettle();
      final b = a.ultima('PUT', '/Proveedores/3')!.data as Map;
      expect(b['id'], 3);
      expect(b['razonSocial'], true);
      expect(b['contacto'], 'Luis');
      expect(b['textoPersonalizado3'], 'x');
      expect(b['numeroPersonalizado1'], isNull);
    },
  );

  testWidgets(
    'Proveedores: nuevo proveedor no exige campos y la pestaña Artículos pide guardar primero',
    (t) async {
      final a = _Adaptador(
        (o) => o.path == '/Proveedores' && o.method == 'GET'
            ? _r(_pag([]))
            : _r({'success': true, 'data': 4, 'message': 'Creado'}),
      );
      await _montar(t, a, const ProveedoresPage());
      await t.tap(find.text('Nuevo proveedor'));
      await t.pumpAndSettle();
      await t.tap(find.text('Artículos'));
      await t.pumpAndSettle();
      expect(
        find.text('Guarda el proveedor para consultar sus artículos'),
        findsOneWidget,
      );
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Guardar').last);
      await t.pumpAndSettle();
      expect(a.ultima('POST', '/Proveedores'), isNotNull);
    },
  );

  test('modelos: ClienteItem y CreditoCliente toleran nulos', () {
    expect(ClienteItem.fromJson({'id': 1}).nombres, '');
    expect(CreditoCliente.fromJson({}).dias, 30);
  });
}
