import 'dart:convert';
import 'dart:typed_data';

import 'package:cloudrs_admin/features/notificaciones/notificaciones_panel.dart';
import 'package:cloudrs_admin/features/shell/permisos_admin.dart';
import 'package:cloudrs_core/auth/auth_controller.dart';
import 'package:cloudrs_core/network/session.dart';
import 'package:cloudrs_core/providers.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Ad implements HttpClientAdapter {
  final llamadas = <String>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? s,
    Future<void>? c,
  ) async {
    llamadas.add('${o.path}?${o.uri.query}');
    final resumen = o.path.endsWith('/resumen');
    final data = resumen
        ? {'totalAlertas': 1}
        : {
            'consultadoUtc': '2026-12-26T12:00:00Z',
            'alertas': {
              'totalItems': 1,
              'totalPages': 1,
              'currentPage': 1,
              'items': [
                if (o.path.contains('reposicion'))
                  {
                    'articuloId': 7,
                    'codigo': 'ART-7',
                    'descripcion': 'Tornillo',
                    'posicionInventario': -2,
                    'puntoReorden': 5,
                    'configuracionValida': false,
                  }
                else
                  {
                    'compraId': 9,
                    'numero': 'PO00009',
                    'proveedor': 'Prov SA',
                    'fechaCreacion': '2026-12-01T08:00:00',
                    'diasPendiente': 25,
                    'estadoRecepcion': 'Parcial',
                    'lineasPendientes': 2,
                  },
              ],
            },
          };
    return ResponseBody.fromString(
      jsonEncode({'success': true, 'data': data}),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _Auth extends AuthController {
  @override
  AuthState build() => AuthState(
    usuario: const Usuario(id: 1, login: 'pm', nombres: 'P', apellidos: 'M'),
    permisos: {PermisosAdmin.acceder},
  );
}

void main() {
  testWidgets('Panel: lista reposición y cambia a compras con sus acciones', (
    t,
  ) async {
    t.view.physicalSize = const Size(1400, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final ad = _Ad();
    final dio = Dio(BaseOptions(baseUrl: 'http://x'))..httpClientAdapter = ad;
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_Auth.new),
          dioProvider.overrideWithValue(dio),
        ],
        child: MaterialApp(
          theme: construirTema(),
          home: const Scaffold(body: NotificacionesPanel()),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('ART-7'), findsOneWidget);
    expect(find.textContaining('Saldo negativo'), findsOneWidget);
    expect(find.textContaining('Revisar nivel de reposición'), findsOneWidget);
    expect(find.text('Ver artículo'), findsOneWidget);

    await t.tap(find.text('Compras pendientes de recibir').first);
    await t.pumpAndSettle();
    expect(find.text('PO00009'), findsOneWidget);
    expect(find.text('Recibir'), findsOneWidget);
    expect(
      ad.llamadas.any(
        (l) =>
            l.startsWith('/Notificaciones/compras-pendientes?') &&
            l.contains('diasMinimos=0'),
      ),
      isTrue,
    );
  });
}
