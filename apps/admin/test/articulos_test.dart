import 'dart:convert';
import 'dart:typed_data';

import 'package:cloudrs_admin/data/articulos_repository.dart';
import 'package:cloudrs_admin/features/articulos/articulos_page.dart';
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

const _art = {
  'id': 5,
  'tipo': 0,
  'codigo': 'A-1',
  'descripcion': 'Teléfono',
  'precio': 100,
  'costo': 60,
  'ultimoCosto': 55,
  'cantidadFisica': 10,
  'cantidadReservada': 2,
  'cantidadDisponible': 8,
  'departamentoId': 3,
  'categoriaId': 9,
  'impuestoId': 1,
  'estado': 'Activo',
  'numeroPersonalizado1': 4,
  'fechaPersonalizada2': '2026-03-05T00:00:00',
};

_Respuesta _api(RequestOptions o, {bool seguimientoFalla = false}) {
  switch (o.path) {
    case '/Articulos/ObtenerArticulos':
      return _r(
        _pag([
          {
            'id': 5,
            'codigo': 'A-1',
            'descripcion': 'Teléfono',
            'precio': 100,
            'cantidadFisica': 10,
            'cantidadReservada': 2,
            'cantidadDisponible': 8,
          },
        ]),
      );
    case '/Articulos/5':
      return _r({'success': true, 'data': _art});
    case '/Articulos/CrearArticulos':
      return _r({'success': true, 'data': 77, 'message': 'ok'});
    case '/Articulos/Actualizar/5':
      return _r({'success': true, 'data': 5});
    case '/articulos/5/seguimiento-series':
    case '/articulos/77/seguimiento-series':
      if (o.method == 'PUT') {
        return seguimientoFalla
            ? _r({'success': false, 'message': 'Serie bloqueada'}, 400)
            : _r({'success': true, 'data': {}});
      }
      return _r({
        'success': true,
        'data': {'requiereSerie': false, 'puedeCambiarRequiereSerie': true},
      });
    case '/Impuestos/ObtenerImpuestosCombo':
      return _r({
        'success': true,
        'data': [
          {'id': 1, 'descripcion': 'ISV 15%'},
        ],
      });
    case '/Departamentos/ObtenerDepartamentosCombo':
      return _r({
        'success': true,
        'data': [
          {'id': 3, 'nombre': 'Tecnología'},
        ],
      });
    case '/Categorias/ObtenerCategoriasPorDepartamento':
      return _r({
        'success': true,
        'data': [
          {'id': 9, 'nombre': 'Celulares'},
        ],
      });
    case '/Articulos/ObtenerEtiquetas':
      return _r({
        'success': true,
        'data': {'SUBDESCRIPCION1_LABEL': 'Color'},
      });
  }
  return _r({'success': true, 'data': []});
}

Finder _campo(String etiqueta) => find.descendant(
  of: find
      .ancestor(of: find.text(etiqueta), matching: find.byType(Column))
      .first,
  matching: find.byType(TextField),
);

void main() {
  testWidgets('Artículos: lista con disponibilidad y reservas', (t) async {
    final a = _Adaptador(_api);
    await _montar(t, a, const ArticulosPage());
    expect(find.text('A-1'), findsOneWidget);
    expect(find.text('Teléfono'), findsOneWidget);
    expect(find.text('Física: 10 · Reservada: 2'), findsOneWidget);
    expect(find.text('2 unidades reservadas'), findsOneWidget);
    expect(find.text('L 100.00'), findsOneWidget);
  });

  testWidgets('Artículos: nuevo exige código y crea con seguimiento', (
    t,
  ) async {
    final a = _Adaptador(_api);
    await _montar(t, a, const ArticulosPage());
    await t.tap(find.text('Nuevo artículo'));
    await t.pumpAndSettle();
    await t.tap(find.text('Estándar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();
    expect(find.text('Código es requerido.'), findsOneWidget);
    expect(a.ultima('POST', '/Articulos/CrearArticulos'), isNull);

    await t.enterText(_campo('Código *'), 'N-1');
    await t.enterText(_campo('Descripción *'), 'Nuevo');
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();
    expect(find.text('Descripción es requerida.'), findsNothing);
    await t.tap(find.text('Guardar').last);
    await t.pumpAndSettle();
    final b = a.ultima('POST', '/Articulos/CrearArticulos')!.data as Map;
    expect(b['codigo'], 'N-1');
    expect(b['tipo'], 0);
    expect(b['cantidad'], 0);
    expect(b['precio'], 0.0);
    expect(a.ultima('PUT', '/articulos/77/seguimiento-series'), isNotNull);
  });

  testWidgets(
    'Artículos: propiedades conserva categoría y campos personalizados',
    (t) async {
      final a = _Adaptador(_api);
      await _montar(t, a, const ArticulosPage());
      await t.tap(find.text('A-1'));
      await t.pump();
      await t.tap(find.text('Propiedades'));
      await t.pumpAndSettle();
      expect(find.text('Propiedades del artículo (Estándar)'), findsOneWidget);
      await t.tap(find.text('Actualizar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Actualizar').last);
      await t.pumpAndSettle();
      final b = a.ultima('PUT', '/Articulos/Actualizar/5')!.data as Map;
      expect(b['categoriaId'], 9);
      expect(b['departamentoId'], 3);
      expect(b['numeroPersonalizado1'], 4.0);
      expect(b['fechaPersonalizada2'], '2026-03-05');
      expect(b['cantidad'], 10);
      expect(b['ultimoCosto'], 55);
      expect(a.ultima('PUT', '/articulos/5/seguimiento-series'), isNotNull);
    },
  );

  testWidgets('Artículos: oferta inválida se rechaza', (t) async {
    final a = _Adaptador(_api);
    await _montar(t, a, const ArticulosPage());
    await t.tap(find.text('A-1'));
    await t.pump();
    await t.tap(find.text('Propiedades'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('En oferta'));
    await t.pumpAndSettle();
    await t.tap(find.text('En oferta'));
    await t.pump();
    await t.enterText(_campo('Precio de oferta *'), '150');
    await t.tap(find.text('Actualizar'));
    await t.pumpAndSettle();
    expect(
      find.text(
        'Precio de oferta no puede ser mayor o igual al precio regular.',
      ),
      findsOneWidget,
    );
    expect(a.ultima('PUT', '/Articulos/Actualizar/5'), isNull);
  });

  testWidgets(
    'Artículos: si falla el seguimiento queda pendiente y se reintenta solo ese paso',
    (t) async {
      var falla = true;
      final a = _Adaptador((o) => _api(o, seguimientoFalla: falla));
      await _montar(t, a, const ArticulosPage());
      await t.tap(find.text('Nuevo artículo'));
      await t.pumpAndSettle();
      await t.tap(find.text('Estándar'));
      await t.pumpAndSettle();
      await t.enterText(_campo('Código *'), 'N-2');
      await t.enterText(_campo('Descripción *'), 'Otro');
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Guardar').last);
      await t.pumpAndSettle();
      expect(find.textContaining('configuración pendiente'), findsWidgets);
      falla = false;
      final antes = a.llamadas
          .where((o) => o.path == '/Articulos/CrearArticulos')
          .length;
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(
        a.llamadas.where((o) => o.path == '/Articulos/CrearArticulos').length,
        antes,
      );
    },
  );

  test('modelos: ArticuloItem y SerieArticulo toleran nulos', () {
    expect(ArticuloItem.fromJson({'id': 1}).codigo, '');
    expect(
      SerieArticulo.fromJson({'situacion': 9}).situacionTexto,
      'Situación 9',
    );
    expect(
      SerieArticulo.fromJson({'condicion': 2}).condicionTexto,
      'Defectuosa',
    );
  });
}
