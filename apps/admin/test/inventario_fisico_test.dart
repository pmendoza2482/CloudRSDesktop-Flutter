import 'dart:convert';
import 'dart:typed_data';

import 'package:cloudrs_admin/features/inventario/inventario_fisico_page.dart';
import 'package:cloudrs_admin/features/shell/permisos_admin.dart';
import 'package:cloudrs_admin/ui/catalogo/catalogo_ui.dart';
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
      PermisosAdmin.inventarioFisicoConsultar,
      PermisosAdmin.inventarioFisicoEditar,
      PermisosAdmin.inventarioFisicoCalcular,
      PermisosAdmin.inventarioFisicoAplicar,
    },
  );
}

class _Adaptador implements HttpClientAdapter {
  _Adaptador(this.responder);
  final ({int status, Object data}) Function(RequestOptions o) responder;
  final llamadas = <RequestOptions>[];

  int cuenta(String metodo, String ruta) =>
      llamadas.where((o) => o.method == metodo && o.path == ruta).length;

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

typedef _Respuesta = ({int status, Object data});
_Respuesta _r(Object d, [int s = 200]) => (status: s, data: d);

Map<String, dynamic> _hoja(String estado, {double? conteo = 3}) => {
  'success': true,
  'data': {
    'id': 1,
    'referencia': 'INV-1',
    'descripcion': 'Conteo',
    'estado': estado,
    'creada': '2026-01-05T10:00:00',
    'version': 2,
    'lineas': [
      {
        'articuloId': 5,
        'codigo': 'A-1',
        'descripcion': 'Teléfono',
        'conteo': conteo,
        'esperado': 5,
        'delta': -2,
        'porcentajeDelta': -40,
      },
      {
        'articuloId': 6,
        'codigo': 'B-2',
        'descripcion': 'Cable',
        'conteo': conteo == null ? null : 4,
        'esperado': 4,
        'delta': 0,
      },
    ],
    'resumen': {'cantidadEsperada': 9, 'valorEsperado': 90},
  },
};

Future<void> _montar(WidgetTester t, _Adaptador a) async {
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
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () => abrirModal(c, const HojaInventarioDialog(id: 1)),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.text('abrir'));
  await t.pumpAndSettle();
}

Finder _enAlerta(String texto) =>
    find.descendant(of: find.byType(AlertDialog), matching: find.text(texto));

void main() {
  testWidgets('hoja abierta: calcular y aplicar', (t) async {
    var estado = 'Abierta';
    final a = _Adaptador((o) {
      final k = '${o.method} ${o.path}';
      if (k == 'GET /inventarios-fisicos/1') return _r(_hoja(estado));
      if (k == 'POST /inventarios-fisicos/1/calcular') {
        estado = 'Calculada';
        return _r(_hoja(estado));
      }
      if (k == 'POST /inventarios-fisicos/1/aplicar') {
        estado = 'Cerrada';
        return _r(_hoja(estado));
      }
      return _r({'success': true, 'data': null});
    });
    await _montar(t, a);
    expect(find.text('Artículos: 2'), findsOneWidget);

    await t.tap(find.widgetWithText(OutlinedButton, 'Calcular'));
    await t.pumpAndSettle();
    await t.tap(_enAlerta('Aceptar'));
    await t.pumpAndSettle();
    expect(a.cuenta('POST', '/inventarios-fisicos/1/calcular'), 1);
    expect(find.text('Discrepancias'), findsOneWidget);

    await t.tap(find.widgetWithText(FilledButton, 'Aplicar inventario'));
    await t.pumpAndSettle();
    await t.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(FilledButton),
      ),
    );
    await t.pumpAndSettle();
    expect(a.cuenta('POST', '/inventarios-fisicos/1/aplicar'), 1);
    expect(
      find.widgetWithText(FilledButton, 'Aplicar inventario'),
      findsNothing,
    );
  });

  testWidgets('conteos pendientes bloquean Calcular', (t) async {
    final a = _Adaptador((o) {
      if (o.path == '/inventarios-fisicos/1') {
        return _r(_hoja('Abierta', conteo: null));
      }
      return _r({'success': true, 'data': null});
    });
    await _montar(t, a);
    expect(find.text('2 pendiente(s) de conteo'), findsOneWidget);
    final b = t.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Calcular'),
    );
    expect(b.onPressed, isNull);
  });

  testWidgets('409 al aplicar recarga y ofrece recalcular', (t) async {
    final a = _Adaptador((o) {
      final k = '${o.method} ${o.path}';
      if (k == 'GET /inventarios-fisicos/1') return _r(_hoja('Calculada'));
      if (k == 'POST /inventarios-fisicos/1/aplicar') {
        return _r({
          'success': false,
          'message': 'Las existencias cambiaron.',
        }, 409);
      }
      return _r(_hoja('Calculada'));
    });
    await _montar(t, a);
    await t.tap(find.widgetWithText(FilledButton, 'Aplicar inventario'));
    await t.pumpAndSettle();
    await t.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(FilledButton),
      ),
    );
    await t.pumpAndSettle();
    expect(a.cuenta('GET', '/inventarios-fisicos/1'), 2);
    expect(find.text('Recalcular inventario'), findsOneWidget);
    expect(a.cuenta('POST', '/inventarios-fisicos/1/calcular'), 0);
    await t.tap(_enAlerta('Recalcular'));
    await t.pumpAndSettle();
    expect(a.cuenta('POST', '/inventarios-fisicos/1/calcular'), 1);
    expect(a.cuenta('POST', '/inventarios-fisicos/1/aplicar'), 1);
  });
}
