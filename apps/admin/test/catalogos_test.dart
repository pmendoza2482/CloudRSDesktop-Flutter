import 'dart:convert';
import 'dart:typed_data';

import 'package:cloudrs_admin/data/catalogos_repository.dart';
import 'package:cloudrs_admin/features/catalogos/departamentos_categorias_page.dart';
import 'package:cloudrs_admin/features/catalogos/formas_pago_page.dart';
import 'package:cloudrs_admin/features/catalogos/impuestos_page.dart';
import 'package:cloudrs_admin/features/catalogos/mensajes_articulo_page.dart';
import 'package:cloudrs_admin/features/shell/permisos_admin.dart';
import 'package:cloudrs_core/auth/auth_controller.dart';
import 'package:cloudrs_core/network/api_exception.dart';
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

typedef _Respuesta = ({int status, Object data});

class _Adaptador implements HttpClientAdapter {
  _Adaptador(this.responder);
  final _Respuesta Function(RequestOptions o) responder;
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

Map<String, dynamic> _pag(
  List<Map<String, dynamic>> items, {
  int pagina = 1,
  int paginas = 1,
}) => {
  'success': true,
  'data': {
    'items': items,
    'totalItems': items.length,
    'totalPages': paginas,
    'currentPage': pagina,
  },
};

Finder get _camposDialogo =>
    find.descendant(of: find.byType(Dialog), matching: find.byType(TextField));

Dio _dio(_Adaptador a) =>
    Dio(BaseOptions(baseUrl: 'http://x'))..httpClientAdapter = a;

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

void main() {
  group('CatalogosRepository', () {
    test('impuestos: manda paginación y filtro y lee la página', () async {
      final a = _Adaptador(
        (o) => (
          status: 200,
          data: _pag(
            [
              {
                'id': 1,
                'codigo': 'ISV',
                'descripcion': 'Impuesto',
                'porcentaje': 15,
              },
            ],
            pagina: 2,
            paginas: 3,
          ),
        ),
      );
      final p = await CatalogosRepository(_dio(a))
          .impuestos(pagina: 2, filtro: ' isv ');
      expect(a.llamadas.single.path, '/Impuestos/ObtenerImpuestos');
      expect(a.llamadas.single.queryParameters, {
        'pageNumber': 2,
        'pageSize': 10,
        'filtro': 'isv',
      });
      expect(p.paginaActual, 2);
      expect(p.totalPaginas, 3);
      expect(p.items.single.porcentaje, 15);
    });

    test(
      'success:false lanza el mensaje del backend con el detalle de errors',
      () async {
        final a = _Adaptador(
          (o) => (
            status: 200,
            data: {
              'success': false,
              'message': 'Inválido',
              'errors': ['Código duplicado'],
            },
          ),
        );
        expect(
          () => CatalogosRepository(_dio(a)).crearImpuesto(
            codigo: 'A',
            descripcion: 'B',
            porcentaje: 1,
            modificadoPor: 'x',
          ),
          throwsA(
            isA<ApiException>().having(
              (e) => e.message,
              'message',
              'Inválido\n\nCódigo duplicado',
            ),
          ),
        );
      },
    );

    test(
      'error HTTP conserva el mensaje del servidor (409 al eliminar)',
      () async {
        final a = _Adaptador(
          (o) => (
            status: 409,
            data: {'success': false, 'message': 'El mensaje está en uso'},
          ),
        );
        expect(
          () => CatalogosRepository(_dio(a)).eliminarMensaje(3),
          throwsA(
            isA<ApiException>().having(
              (e) => e.message,
              'message',
              'El mensaje está en uso',
            ),
          ),
        );
      },
    );

    test('flujo de caja y terminales actualizan con PUT a la raíz incluyendo el id', () async {
      final a = _Adaptador(
        (o) => (status: 200, data: {'success': true, 'message': 'ok'}),
      );
      final r = CatalogosRepository(_dio(a));
      await r.actualizarFlujoCajaTipo(
        4,
        codigo: 'C',
        descripcion: 'D',
        tipo: 2,
      );
      expect(a.ultima('PUT', '/FlujoCajaTipos')!.data, {
        'id': 4,
        'codigo': 'C',
        'descripcion': 'D',
        'tipo': 2,
      });
      await r.actualizarTerminal(
        9,
        const TerminalDatos(
          numero: 2,
          descripcion: 'Caja',
          impresora1Driver: true,
        ),
        'pm',
      );
      final body = a.ultima('PUT', '/Terminal')!.data as Map;
      expect(body['id'], 9);
      expect(body['impresora1Driver'], true);
      expect(body['modificadoPor'], 'pm');
    });
  });

  testWidgets(
    'Impuestos: lista, ordena por porcentaje y crea con confirmación',
    (t) async {
      final a = _Adaptador((o) {
        if (o.method == 'GET') {
          return (
            status: 200,
            data: _pag([
              {
                'id': 1,
                'codigo': 'ISV15',
                'descripcion': 'Impuesto 15',
                'porcentaje': 15,
              },
              {
                'id': 2,
                'codigo': 'ISV18',
                'descripcion': 'Impuesto 18',
                'porcentaje': 18,
              },
              {
                'id': 3,
                'codigo': 'EXE',
                'descripcion': 'Exento',
                'porcentaje': 0,
              },
            ]),
          );
        }
        return (
          status: 200,
          data: {
            'success': true,
            'message': 'Impuesto creado exitosamente.',
            'data': 5,
          },
        );
      });
      await _montar(t, a, const ImpuestosPage());

      expect(find.text('ISV15'), findsOneWidget);
      expect(find.text('Página 1 de 1'), findsOneWidget);
      expect(find.text('(Total: 3)'), findsOneWidget);

      // Orden ascendente por porcentaje: Exento primero
      await t.tap(find.text('Porcentaje'));
      await t.pumpAndSettle();
      expect(
        t.getTopLeft(find.text('EXE')).dy,
        lessThan(t.getTopLeft(find.text('ISV15')).dy),
      );

      // Propiedades está deshabilitado sin selección
      final props = find.widgetWithText(TextButton, 'Propiedades');
      expect(t.widget<TextButton>(props).onPressed, isNull);

      // Nuevo → validación
      await t.tap(find.text('Nuevo impuesto'));
      await t.pumpAndSettle();
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(
        a.ultima('POST', '/Impuestos'),
        isNull,
        reason: 'sin código no debe enviar',
      );

      final campos = _camposDialogo;
      await t.enterText(campos.at(0), 'ISV20');
      await t.enterText(campos.at(1), 'Impuesto 20');
      await t.enterText(campos.at(2), '20');
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(
        find.text('Vas a crear un nuevo impuesto, ¿Deseas continuar?'),
        findsOneWidget,
      );
      await t.tap(find.text('Guardar').last);
      await t.pumpAndSettle();

      final body = a.ultima('POST', '/Impuestos')!.data as Map;
      expect(body, {
        'codigo': 'ISV20',
        'descripcion': 'Impuesto 20',
        'porcentaje': 20.0,
        'modificadoPor': 'Pedro Mendoza',
      });
      // Recarga el listado tras guardar
      expect(a.llamadas.where((o) => o.method == 'GET').length, 2);
    },
  );

  testWidgets(
    'Impuestos: seleccionar fila habilita Propiedades y edita con PUT /Impuestos/{id}',
    (t) async {
      final a = _Adaptador(
        (o) => o.method == 'GET'
            ? (
                status: 200,
                data: _pag([
                  {
                    'id': 7,
                    'codigo': 'ISV15',
                    'descripcion': 'Impuesto 15',
                    'porcentaje': 15,
                  },
                ]),
              )
            : (
                status: 200,
                data: {'success': true, 'message': 'Actualizado', 'data': 'ok'},
              ),
      );
      await _montar(t, a, const ImpuestosPage());
      await t.tap(find.text('ISV15'));
      await t.pumpAndSettle();
      await t.tap(find.text('Propiedades'));
      await t.pumpAndSettle();
      expect(find.text('Propiedades del impuesto'), findsOneWidget);
      await t.enterText(_camposDialogo.at(1), 'Nuevo nombre');
      await t.tap(find.text('Actualizar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Actualizar').last);
      await t.pumpAndSettle();
      final o = a.ultima('PUT', '/Impuestos/7')!;
      expect((o.data as Map)['descripcion'], 'Nuevo nombre');
      expect((o.data as Map)['id'], 7);
    },
  );

  testWidgets(
    'Impuestos: la búsqueda espera 300 ms y reinicia en la página 1',
    (t) async {
      final a = _Adaptador(
        (o) => (
          status: 200,
          data: _pag([
            {'id': 1, 'codigo': 'ISV', 'descripcion': 'x', 'porcentaje': 1},
          ]),
        ),
      );
      await _montar(t, a, const ImpuestosPage());
      await t.enterText(find.byType(TextField).first, 'isv');
      await t.pump(const Duration(milliseconds: 100));
      expect(a.llamadas.length, 1, reason: 'aún dentro del retardo');
      await t.pump(const Duration(milliseconds: 300));
      await t.pumpAndSettle();
      expect(a.llamadas.last.queryParameters['filtro'], 'isv');
      expect(a.llamadas.last.queryParameters['pageNumber'], 1);
    },
  );

  testWidgets('Formas de pago: "Es crédito" apaga y bloquea "Mostrar en Web"', (
    t,
  ) async {
    final a = _Adaptador(
      (o) => o.method == 'GET'
          ? (
              status: 200,
              data: _pag([
                {
                  'id': 1,
                  'codigo': 'EFE',
                  'descripcion': 'Efectivo',
                  'ordenVisualizacion': 1,
                  'mostrarEnPos': true,
                  'mostrarEnWeb': true,
                  'esCredito': false,
                },
              ]),
            )
          : (status: 200, data: {'success': true, 'message': 'Listo'}),
    );
    await _montar(t, a, const FormasPagoPage());
    await t.tap(find.text('Efectivo'));
    await t.pumpAndSettle();
    await t.tap(find.text('Propiedades'));
    await t.pumpAndSettle();
    await t.tap(find.text('Es crédito'));
    await t.pumpAndSettle();
    expect(
      find.text('No disponible para formas de pago a crédito'),
      findsOneWidget,
    );
    await t.tap(find.text('Actualizar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Actualizar').last);
    await t.pumpAndSettle();
    final body = a.ultima('PUT', '/FormaPago/1')!.data as Map;
    expect(body['esCredito'], true);
    expect(body['mostrarEnWeb'], false);
    expect(body['mostrarEnPos'], true);
  });

  testWidgets(
    'Mensajes de artículo: eliminar pide confirmación y llama DELETE',
    (t) async {
      final a = _Adaptador((o) {
        if (o.method == 'DELETE') {
          return (status: 200, data: {'success': true, 'message': 'Eliminado'});
        }
        return (
          status: 200,
          data: _pag([
            {
              'id': 3,
              'titulo': 'Garantía',
              'mensaje': 'Un año',
              'modificadoPor': 'pm',
              'fechaModificacion': '2026-12-01T10:30:00',
            },
          ]),
        );
      });
      await _montar(t, a, const MensajesArticuloPage());
      expect(find.text('01/12/2026 10:30'), findsOneWidget);
      await t.tap(find.text('Garantía'));
      await t.pumpAndSettle();
      await t.tap(find.text('Eliminar').first);
      await t.pumpAndSettle();
      expect(
        find.text('Vas a eliminar el mensaje "Garantía", ¿Deseas continuar?'),
        findsOneWidget,
      );
      await t.tap(find.text('Eliminar').last);
      await t.pumpAndSettle();
      expect(a.ultima('DELETE', '/ArticuloMensajes/Eliminar/3'), isNotNull);
    },
  );

  testWidgets(
    'Departamentos y categorías: seleccionar un departamento carga sus categorías',
    (t) async {
      final a = _Adaptador((o) {
        if (o.path == '/Departamentos/ObtenerDepartamentos') {
          return (
            status: 200,
            data: _pag([
              {'id': 1, 'codigo': 'JUE', 'nombre': 'Juegos'},
            ]),
          );
        }
        if (o.path == '/Categorias/CategoriasPorDepartamentoPaginado') {
          return (
            status: 200,
            data: _pag([
              {'id': 10, 'codigo': 'MESA', 'nombre': 'Juegos de mesa'},
            ]),
          );
        }
        return (
          status: 200,
          data: {'success': true, 'message': 'Categoría creada correctamente.'},
        );
      });
      await _montar(t, a, const DepartamentosCategoriasPage());
      expect(find.textContaining('Seleccione un departamento'), findsOneWidget);
      await t.tap(find.text('Juegos'));
      await t.pumpAndSettle();
      expect(find.text('Juegos de mesa'), findsOneWidget);
      expect(
        a
            .ultima('GET', '/Categorias/CategoriasPorDepartamentoPaginado')!
            .queryParameters['departamentoId'],
        1,
      );

      await t.tap(find.text('Agregar').last);
      await t.pumpAndSettle();
      expect(find.text('Nueva categoría'), findsOneWidget);
      await t.enterText(_camposDialogo.at(0), 'RPG');
      await t.enterText(_camposDialogo.at(1), 'Rol');
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      final body = a.ultima('POST', '/Categorias/Crear')!.data as Map;
      expect(body['departamentoId'], 1);
      expect(body['codigo'], 'RPG');
    },
  );
}
