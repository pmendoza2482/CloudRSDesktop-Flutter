import 'dart:convert';
import 'dart:typed_data';

import 'package:cloudrs_admin/features/inventario/importar_excel.dart';
import 'package:cloudrs_admin/features/reportes/exportador.dart';
import 'package:cloudrs_admin/features/reportes/reporte_modelo.dart';
import 'package:cloudrs_admin/features/reportes/xlsx_lector.dart';
import 'package:cloudrs_admin/features/tickets/ticket_dialog.dart';
import 'package:cloudrs_core/providers.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Ad implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? s,
    Future<void>? c,
  ) async => ResponseBody.fromString(
    jsonEncode({
      'success': true,
      'data': {'ticketHtml': '<?xml version="1.0"?><div>TOTAL A PAGAR</div>'},
    }),
    200,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
  @override
  void close({bool force = false}) {}
}

void main() {
  test('xlsx: la plantilla se lee de vuelta con su encabezado', () {
    final f = leerXlsx(construirPlantillaInventario())!;
    expect(f.first, ['Código', 'Conteo']);
  });

  test('xlsx: lo exportado se puede leer (texto y números)', () {
    final b = construirXlsx(
      const DocReporte(
        titulo: 'T',
        columnas: [
          ColRep('a', 'Código'),
          ColRep('b', 'Conteo', tipo: TipoCol.numero),
        ],
        filas: [
          {'a': '007', 'b': 3.5},
        ],
      ),
    );
    final f = leerXlsx(b)!;
    final fila = f.firstWhere((r) => r.isNotEmpty && r.first == '007');
    expect(fila[1], 3.5);
  });

  test('importación: valida columnas, negativos, duplicados y vacíos', () {
    var p = parsearImportacion([
      ['Nombre', 'X'],
    ], {});
    expect(p.errores.single.mensaje, contains('columnas'));

    p = parsearImportacion([
      ['Código', 'Conteo'],
      ['A1', 2.456],
      ['a1', 1],
      ['B2', -1],
      ['C3', 'x'],
      ['', ''],
      [123.0, ''],
    ], {});
    final m = p.errores.map((e) => e.mensaje).join('|');
    expect(m, contains('duplicado'));
    expect(m, contains('negativo'));
    expect(m, contains('número válido'));
    expect(p.filas.first.conteo, 2.46);
    expect(p.filas.last.codigo, '123');
    expect(p.filas.last.conteo, isNull);

    expect(
      parsearImportacion([
        ['Código', 'Cantidad'],
      ], {}).errores.single.mensaje,
      contains('no contiene'),
    );
  });

  testWidgets('Ticket: muestra el HTML sin la declaración xml', (t) async {
    final dio = Dio(BaseOptions(baseUrl: 'http://x'))
      ..httpClientAdapter = _Ad();
    await t.pumpWidget(
      ProviderScope(
        overrides: [dioProvider.overrideWithValue(dio)],
        child: MaterialApp(
          theme: construirTema(),
          home: const Scaffold(body: TicketDialog.transaccion(55)),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('Transacción 55'), findsOneWidget);
    expect(
      find.textContaining('TOTAL A PAGAR', findRichText: true),
      findsOneWidget,
    );
  });
}
