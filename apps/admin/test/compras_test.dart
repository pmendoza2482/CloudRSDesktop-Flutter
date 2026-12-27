import 'dart:convert';
import 'dart:typed_data';

import 'package:cloudrs_admin/features/compras/documentos_page.dart';
import 'package:cloudrs_admin/features/compras/recepcion_dialog.dart';
import 'package:cloudrs_admin/features/compras/series_local.dart';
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
    permisos: {PermisosAdmin.acceder},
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

_Respuesta _r(Object d, [int s = 200]) => (status: s, data: d);
typedef _Respuesta = ({int status, Object data});

Finder _campo(String etiqueta) => find.descendant(
  of: find
      .ancestor(of: find.text(etiqueta), matching: find.byType(Column))
      .first,
  matching: find.byType(TextField),
);

const _saldo = {
  'compraId': 4,
  'numero': 'PO00004',
  'estado': 0,
  'estadoRecepcion': 'Pendiente',
  'detalles': [
    {
      'detalleId': 40,
      'articuloId': 5,
      'codigo': 'A-1',
      'descripcion': 'Teléfono',
      'requiereSerie': false,
      'cantidadOrdenada': 10,
      'cantidadRecibida': 0,
      'cantidadPendiente': 10,
    },
  ],
};

_Respuesta _api(
  RequestOptions o, {
  Map<String, dynamic> saldo = _saldo,
  int statusRecepcion = 200,
}) {
  switch ('${o.method} ${o.path}') {
    case 'GET /TransaccionesInventarioControllerr':
      return _r(
        _pag([
          {
            'id': 4,
            'transaccionNumero': 'PO00004',
            'estado': 0,
            'desde': 'Proveedor X',
            'enviarA': 'Tienda1',
          },
        ]),
      );
    case 'GET /TransaccionesInventarioControllerr/4':
      return _r({
        'success': true,
        'data': {
          'transaccionNumero': 'PO00004',
          'tipo': 0,
          'estado': 0,
          'titulo': 'Pedido',
          'desde': 'Proveedor X',
          'enviarA': 'Tienda1',
          'fechaTransaccion': '2026-12-01T00:00:00',
          'proveedorId': 2,
          'detalles': [
            {
              'id': 40,
              'articuloId': 5,
              'codigo': 'A-1',
              'descripcionArticulo': 'Teléfono',
              'cantidadOrdenada': 10,
              'precio': 60,
              'tasaImpositiva': 15,
            },
          ],
        },
      });
    case 'PUT /TransaccionesInventarioControllerr/4':
    case 'POST /TransaccionesInventarioControllerr':
      return _r({'success': true, 'data': 1});
    case 'GET /compras/4/recepcion-pendiente':
      return _r({'success': true, 'data': saldo});
    case 'GET /compras/4/recepciones':
      return _r({
        'success': true,
        'data': {
          'items': [],
          'totalItems': 0,
          'totalPages': 0,
          'currentPage': 1,
        },
      });
    case 'POST /compras/4/recepciones':
      if (statusRecepcion != 200) {
        return _r({'success': false, 'message': 'Caído'}, statusRecepcion);
      }
      return _r({
        'success': true,
        'data': {
          'recepcionId': 9,
          'compraId': 4,
          'solicitudId': (o.data as Map)['solicitudId'],
          'fechaUtc': '2026-12-26T10:00:00Z',
          'detalles': [],
        },
      });
    case 'GET /Proveedores/ObtenerProveedoresCombo':
      return _r({
        'success': true,
        'data': [
          {'id': 2, 'nombres': 'Proveedor', 'apellidos': 'X'},
        ],
      });
    case 'GET /ProveedorArticulo/ObtenerProveedorArticulo':
      return _r({
        'success': true,
        'perteneceProveedor': true,
        'data': {
          'articuloId': 5,
          'codigo': 'A-1',
          'descripcionArticulo': 'Teléfono',
          'costo': 60,
          'impuesto': 15,
          'cantidadOrdenada': 0,
        },
      });
    case 'GET /articulos/5/seguimiento-series':
      return _r({
        'success': true,
        'data': {'requiereSerie': false, 'puedeCambiarRequiereSerie': true},
      });
    case 'GET /Articulos/5':
      return _r({
        'success': true,
        'data': {'cantidad': 10},
      });
  }
  return _r({'success': true, 'data': []});
}

void main() {
  testWidgets(
    'Compras: lista y solo muestra Recibir orden con selección abierta',
    (t) async {
      final a = _Adaptador(_api);
      await _montar(t, a, const DocumentosPage(tipo: 0));
      expect(find.text('PO00004'), findsOneWidget);
      expect(find.text('Abierta'), findsOneWidget);
      expect(
        a
            .ultima('GET', '/TransaccionesInventarioControllerr')!
            .queryParameters['tipo'],
        0,
      );
      expect(find.text('Recibir orden'), findsNothing);
      await t.tap(find.text('PO00004'));
      await t.pump();
      expect(find.text('Recibir orden'), findsOneWidget);
    },
  );

  testWidgets('Salidas: consulta con tipo 3', (t) async {
    final a = _Adaptador(_api);
    await _montar(t, a, const DocumentosPage(tipo: 3));
    expect(find.text('Salidas'), findsOneWidget);
    expect(
      a
          .ultima('GET', '/TransaccionesInventarioControllerr')!
          .queryParameters['tipo'],
      3,
    );
  });

  testWidgets(
    'Compras: nueva orden exige proveedor, agrega por código y crea',
    (t) async {
      final a = _Adaptador(_api);
      await _montar(t, a, const DocumentosPage(tipo: 0));
      await t.tap(find.text('Nuevo'));
      await t.pumpAndSettle();
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(a.ultima('POST', '/TransaccionesInventarioControllerr'), isNull);

      await t.tap(find.byType(DropdownButtonFormField<int?>));
      await t.pumpAndSettle();
      await t.tap(find.text('Proveedor X').last);
      await t.pumpAndSettle();
      await t.enterText(_campo('Código de artículo'), 'A-1');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(find.text('Teléfono'), findsWidgets);
      // Ctd 1, costo 60, 15 % => importe 60, impuesto 9
      expect(find.text('L 60.00'), findsWidgets);
      expect(find.text('L 9.00'), findsWidgets);

      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Crear Orden'));
      await t.pumpAndSettle();
      final b =
          a.ultima('POST', '/TransaccionesInventarioControllerr')!.data as Map;
      expect(b['tipo'], 0);
      expect(b['estado'], 0);
      expect(b['proveedorId'], 2);
      expect(b['desde'], 'Proveedor X');
      final d = (b['detalles'] as List).single as Map;
      expect(d['articuloId'], 5);
      expect(d['precio'], 60);
      expect(d['tasaImpositiva'], 15);
      expect(d['movimientoCapitalId'], 0);
    },
  );

  testWidgets('Compras: propiedades editable actualiza con ids de línea', (
    t,
  ) async {
    final a = _Adaptador(_api);
    await _montar(t, a, const DocumentosPage(tipo: 0));
    await t.tap(find.text('PO00004'));
    await t.pump();
    await t.tap(find.text('Propiedades'));
    await t.pumpAndSettle();
    await t.tap(find.text('Actualizar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Actualizar').last);
    await t.pumpAndSettle();
    final b =
        a.ultima('PUT', '/TransaccionesInventarioControllerr/4')!.data as Map;
    expect(b['desde'], 'Proveedor X');
    final d = (b['detalles'] as List).single as Map;
    expect(d['id'], 40);
    expect(d['transaccionInventarioId'], 4);
  });

  testWidgets(
    'Compras: con mercancía recibida las propiedades son solo lectura',
    (t) async {
      final conRecibido = {
        ..._saldo,
        'detalles': [
          {...(_saldo['detalles'] as List).first as Map, 'cantidadRecibida': 2},
        ],
      };
      final a = _Adaptador((o) => _api(o, saldo: conRecibido));
      await _montar(t, a, const DocumentosPage(tipo: 0));
      await t.tap(find.text('PO00004'));
      await t.pump();
      await t.tap(find.text('Propiedades'));
      await t.pumpAndSettle();
      expect(find.textContaining('Solo lectura'), findsOneWidget);
      expect(find.text('Actualizar'), findsNothing);
    },
  );

  testWidgets(
    'Recepción: valida, envía con UUID y conserva la entrega si el servidor falla',
    (t) async {
      var estado = 503;
      final a = _Adaptador((o) => _api(o, statusRecepcion: estado));
      await _montar(t, a, const DocumentosPage(tipo: 0));
      await t.tap(find.text('PO00004'));
      await t.pump();
      await t.tap(find.text('Recibir orden'));
      await t.pumpAndSettle();
      expect(find.text('Recibir orden PO00004'), findsOneWidget);
      expect(
        find.text('Seleccione entre 1 y 200 líneas para esta entrega.'),
        findsOneWidget,
      );

      await t.enterText(_campo('Cantidad a recibir en esta operación'), '11');
      await t.pump();
      expect(
        find.text(
          'La cantidad a recibir no puede superar la cantidad pendiente.',
        ),
        findsWidgets,
      );
      await t.enterText(_campo('Cantidad a recibir en esta operación'), '4');
      await t.pump();
      await t.tap(find.text('Confirmar entrega'));
      await t.pumpAndSettle();
      await t.tap(find.text('Recibir Orden'));
      await t.pumpAndSettle();
      final b1 = a.ultima('POST', '/compras/4/recepciones')!.data as Map;
      expect(b1['detalles'], [
        {'transaccionInventarioDetalleId': 40, 'cantidad': 4.0, 'series': []},
      ]);
      expect(find.textContaining('Resultado no confirmado'), findsOneWidget);
      expect(find.text('Reintentar misma entrega'), findsOneWidget);

      estado = 200;
      await t.tap(find.text('Reintentar misma entrega'));
      await t.pumpAndSettle();
      await t.tap(find.text('Recibir Orden'));
      await t.pumpAndSettle();
      final b2 = a.ultima('POST', '/compras/4/recepciones')!.data as Map;
      expect(b2['solicitudId'], b1['solicitudId']);
      expect(find.text('Recepción 9 confirmada'), findsOneWidget);
    },
  );

  testWidgets('Series: la captura exige una serie por unidad', (t) async {
    final serie = {
      ..._saldo,
      'detalles': [
        {...(_saldo['detalles'] as List).first as Map, 'requiereSerie': true},
      ],
    };
    final a = _Adaptador((o) => _api(o, saldo: serie));
    await _montar(t, a, const DocumentosPage(tipo: 0));
    await t.tap(find.text('PO00004'));
    await t.pump();
    await t.tap(find.text('Recibir orden'));
    await t.pumpAndSettle();
    await t.enterText(_campo('Cantidad a recibir en esta operación'), '2');
    await t.pump();
    expect(
      find.text('0 de 2 series capturadas · 2 pendientes'),
      findsOneWidget,
    );
    final campoSerie = find.descendant(
      of: find.byType(CapturaSeries),
      matching: find.byType(TextField),
    );
    await t.ensureVisible(campoSerie);
    await t.enterText(campoSerie, 'S1');
    await t.ensureVisible(find.text('Agregar'));
    await t.tap(find.text('Agregar'));
    await t.pump();
    expect(
      find.text('1 de 2 series capturadas · 1 pendientes'),
      findsOneWidget,
    );
    expect(
      find.text('Se requiere una serie por unidad: 1 de 2 capturadas.'),
      findsWidgets,
    );
  });

  test('validaciones de series y garantía', () {
    expect(validarCantidad(1.5, true), isNotNull);
    expect(validarCantidad(3, false, 2), isNotNull);
    expect(validarSeries(['a', 'a'], 2), contains('repetidas'));
    expect(validarGarantia(requiereSerie: true), isNotNull);
    expect(validarGarantia(requiereSerie: false), isNull);
    expect(
      validarGarantia(requiereSerie: true, meses: 12, condiciones: 'x'),
      isNull,
    );
  });
}
