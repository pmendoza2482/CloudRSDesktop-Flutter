import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cloudrs_admin/features/reportes/analisis_ventas_page.dart';
import 'package:cloudrs_admin/features/reportes/cartera_page.dart';
import 'package:cloudrs_admin/features/reportes/exportador.dart';
import 'package:cloudrs_admin/features/reportes/reporte_modelo.dart';
import 'package:cloudrs_admin/features/reportes/reportes_pages.dart';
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
  _Adaptador([this.rutas = const {}]);
  final Map<String, Object> rutas;
  final llamadas = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? s,
    Future<void>? c,
  ) async {
    llamadas.add(o);
    Object data = rutas[o.path] ?? {'success': true, 'data': []};
    if (o.path == '/Reportes/compras') {
      data = {
        'success': true,
        'data': [
          {
            'numero': 'PO00001',
            'titulo': 'Pedido',
            'fechaCreacion': '2026-01-05T12:00:00',
            'proveedor': 'ACME',
            'estado': 'Abierta',
            'cantidadOrdenada': 10,
            'cantidadRecibida': 4,
            'subTotal': 100,
            'impuesto': 15,
            'total': 115,
          },
          {
            'numero': 'PO00002',
            'titulo': 'Otro',
            'fechaCreacion': '2026-01-06T12:00:00',
            'proveedor': 'ACME',
            'estado': 'Cerrada',
            'cantidadOrdenada': 5,
            'cantidadRecibida': 5,
            'subTotal': 50,
            'impuesto': 7.5,
            'total': 57.5,
          },
        ],
      };
    }
    return ResponseBody.fromString(
      jsonEncode(data),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('formatearCelda: nulos vacíos y porcentajes en su escala', () {
    expect(
      formatearCelda(const ColRep('a', 'A', tipo: TipoCol.dinero), null),
      '',
    );
    expect(
      formatearCelda(const ColRep('a', 'A', tipo: TipoCol.fraccion), 0.256),
      '25.60%',
    );
    expect(
      formatearCelda(const ColRep('a', 'A', tipo: TipoCol.porcentaje), 25.6),
      '25.60%',
    );
  });

  test('Excel: paquete xlsx válido con datos, total y números', () {
    const doc = DocReporte(
      titulo: 'Reporte de prueba',
      filtros: 'Filtros: X = 1',
      columnas: [
        ColRep('n', 'Nombre'),
        ColRep('t', 'Total', tipo: TipoCol.dinero),
      ],
      filas: [
        {'n': 'Ñandú & <co>', 't': 12.5},
        {'n': 'B', 't': null},
      ],
      totales: {'t': 12.5},
    );
    final bytes = construirXlsx(doc);
    final a = ZipDecoder().decodeBytes(bytes);
    final nombres = a.files.map((f) => f.name).toSet();
    expect(
      nombres,
      containsAll([
        '[Content_Types].xml',
        'xl/workbook.xml',
        'xl/styles.xml',
        'xl/worksheets/sheet1.xml',
      ]),
    );
    final hoja = utf8.decode(
      a.files.firstWhere((f) => f.name == 'xl/worksheets/sheet1.xml').content,
    );
    expect(hoja, contains('Ñandú &amp; &lt;co&gt;'));
    expect(hoja, contains('<v>12.5</v>'));
    expect(hoja, contains('>Total<'));
  });

  test('PDF: genera un documento', () async {
    const doc = DocReporte(
      titulo: 'Reporte',
      columnas: [
        ColRep('n', 'Nombre'),
        ColRep('t', 'Total', tipo: TipoCol.dinero),
      ],
      filas: [
        {'n': 'A', 't': 1},
      ],
      totales: {'t': 1},
    );
    final pdf = await construirPdf(doc);
    expect(String.fromCharCodes(pdf.take(4)), '%PDF');
  });

  testWidgets(
    'Compras: Generar consulta, suma totales y no envía filtros vacíos',
    (t) async {
      t.view.physicalSize = const Size(1500, 1000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final a = _Adaptador();
      final dio = Dio(BaseOptions(baseUrl: 'http://x'))..httpClientAdapter = a;
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_AuthFalso.new),
            dioProvider.overrideWithValue(dio),
          ],
          child: MaterialApp(
            theme: construirTema(),
            home: const Scaffold(body: ReporteComprasPage()),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.text('Indica los parámetros y pulsa Generar.'),
        findsOneWidget,
      );
      await t.tap(find.widgetWithText(FilledButton, 'Generar'));
      await t.pumpAndSettle();
      final o = a.llamadas.lastWhere((o) => o.path == '/Reportes/compras');
      final cuerpo = o.data as Map;
      expect(cuerpo.containsKey('filters'), isFalse);
      expect(cuerpo['pageNumber'], 1);
      expect(find.text('PO00001'), findsOneWidget);
      expect(find.text('PO00002'), findsOneWidget);
      // Total de ambas filas: 172.50 (tarjeta y pie).
      expect(find.text('L 172.50'), findsWidgets);
    },
  );

  Future<_Adaptador> montar(WidgetTester t, Widget w, _Adaptador a) async {
    t.view.physicalSize = const Size(1600, 1100);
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
          home: Scaffold(body: w),
        ),
      ),
    );
    await t.pumpAndSettle();
    return a;
  }

  testWidgets('Cartera: Generar envía filtros y muestra resumen y filas', (
    t,
  ) async {
    final a = _Adaptador({
      '/credito/reportes/cartera/clientes': {
        'success': true,
        'data': {
          'fechaCorte': '2026-12-26',
          'resumen': {
            'clientes': 1,
            'facturas': 2,
            'saldoPendiente': 500,
            'saldoVencido': 200,
            'alDia': 300,
          },
          'detalle': {
            'totalItems': 1,
            'totalPages': 1,
            'currentPage': 1,
            'items': [
              {
                'clienteId': 7,
                'nombre': 'Ana Pérez',
                'numeroCuenta': 'C-7',
                'creditoHabilitado': false,
                'facturas': 2,
                'saldoPendiente': 500,
              },
            ],
          },
        },
      },
    });
    await montar(t, const ReporteCarteraCreditoPage(), a);
    await t.enterText(find.byType(TextField).first, 'Ana');
    await t.tap(find.widgetWithText(FilledButton, 'Generar'));
    await t.pumpAndSettle();
    final o = a.llamadas.lastWhere(
      (o) => o.path == '/credito/reportes/cartera/clientes',
    );
    expect(o.queryParameters['filtro'], 'Ana');
    expect(o.queryParameters.containsKey('soloVencidos'), isFalse);
    expect(find.text('Ana Pérez (crédito deshabilitado)'), findsOneWidget);
    expect(find.text('L 500.00'), findsWidgets);
    expect(find.text('Estado de cuenta'), findsOneWidget);
  });

  testWidgets('Análisis de ventas: consulta dashboard y detalle del mes', (
    t,
  ) async {
    final a = _Adaptador({
      '/Reportes/ventas/dashboard': {
        'success': true,
        'data': {
          'actual': {'ventaNeta': 1234.5, 'ticketsVenta': 3},
          'variaciones': {'ventaNetaPorcentaje': 12.34},
          'periodoAnterior': {'desde': '2026-11-01', 'hasta': '2026-11-26'},
          'serieActual': [
            {
              'indice': 0,
              'desde': '2026-12-01',
              'hasta': '2026-12-01',
              'valores': {'ventaNeta': 10},
            },
          ],
          'serieAnterior': [],
          'departamentos': [
            {
              'departamentoId': 1,
              'departamento': 'Lácteos',
              'esOtros': false,
              'valores': {'ventaNeta': 50},
            },
          ],
        },
      },
      '/Reportes/ventas/dashboard/detalle': {
        'success': true,
        'data': {
          'items': [],
          'totalItems': 0,
          'totalPages': 1,
          'currentPage': 1,
        },
      },
    });
    await montar(t, const AnalisisVentasPage(), a);
    final d = a.llamadas.lastWhere(
      (o) => o.path == '/Reportes/ventas/dashboard',
    );
    expect((d.data as Map)['granularidad'], 'Dia');
    expect((d.data as Map)['tipoMovimiento'], 'Todos');
    expect(
      a.llamadas.any((o) => o.path == '/Reportes/ventas/dashboard/detalle'),
      isTrue,
    );
    expect(find.text('L 1,234.50'), findsOneWidget);
    expect(find.text('+12.3%'), findsOneWidget);
    expect(find.text('Lácteos'), findsOneWidget);
    expect(find.text('Sin líneas en el periodo.'), findsOneWidget);
  });
}
