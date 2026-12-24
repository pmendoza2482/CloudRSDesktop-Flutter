import 'dart:io';

import 'package:cloudrsdesktop/core/network/api_exception.dart';
import 'package:cloudrsdesktop/core/network/api_response.dart';
import 'package:cloudrsdesktop/core/network/session.dart';
import 'package:cloudrsdesktop/features/auth/auth_controller.dart';
import 'package:cloudrsdesktop/features/pos/application/pos_controller.dart';
import 'package:cloudrsdesktop/features/pos/data/pending_sale_store.dart';
import 'package:cloudrsdesktop/features/pos/data/pos_models.dart';
import 'package:cloudrsdesktop/features/pos/data/pos_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

class FakeAuth extends AuthController {
  @override
  AuthState build() => const AuthState(usuario: Usuario(id: 5, login: 'cajero'), permisos: {'pos.acceder'});
}

class FakeRepo extends PosRepository {
  FakeRepo() : super(Dio());

  /// Cola de respuestas de GuardarVenta: cada elemento es VentaRespuesta o ApiException.
  final guardar = <Object>[];
  final consultas = <Object>[];
  final enviados = <Map<String, dynamic>>[];
  int llamadasConsulta = 0;

  @override
  Future<VentaRespuesta> guardarVenta(Map<String, dynamic> body) async {
    enviados.add(body);
    final r = guardar.removeAt(0);
    if (r is ApiException) throw r;
    return r as VentaRespuesta;
  }

  @override
  Future<VentaRespuesta> ventaPorSolicitud(String id) async {
    llamadasConsulta++;
    final r = consultas.isEmpty ? ApiException('sin dato', statusCode: 404) : consultas.removeAt(0);
    if (r is ApiException) throw r;
    return r as VentaRespuesta;
  }

  @override
  Future<ApiResponse<ArticuloPos>> articuloPorCodigo(String codigo) async => const ApiResponse(
      success: true,
      data: ArticuloPos(id: 1, codigo: 'A1', descripcion: 'Art', precio: 100, cantidad: 10, impuestoId: 0));

  @override
  Future<ApiResponse<List<SerieVentaFactura>>> seriesVenta(int id) async =>
      const ApiResponse(success: true, data: []);

  @override
  Future<ApiResponse<Pagina<SerieDisponible>>> seriesDisponibles(int a,
          {String? numeroSerie, int page = 1, int size = 20, int? ordenOnlineId}) async =>
      const ApiResponse(success: true, data: Pagina(items: []));
}

Future<bool> confirmarSi({
  required String titulo,
  required String mensaje,
  String confirmar = '',
  String cancelar = '',
  bool advertencia = false,
}) async =>
    true;

void main() {
  late Directory tmp;
  late FakeRepo repo;
  late ProviderContainer c;
  late PendingSaleStore store;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('cloudrs_venta');
    repo = FakeRepo();
    store = PendingSaleStore([Directory(tmp.path)]);
    c = ProviderContainer(overrides: [
      posRepositoryProvider.overrideWithValue(repo),
      pendingSaleStoreProvider.overrideWithValue(store),
      authControllerProvider.overrideWith(FakeAuth.new),
    ]);
    final ctrl = c.read(posControllerProvider.notifier);
    await ctrl.agregarPorCodigo('A1', confirmarSi); // 1 x L100 sin impuesto
    final efectivo = FormaPagoPos(id: 1, descripcion: 'Efectivo', total: 100);
    // El diálogo de cobro carga las formas de pago; aquí se inyectan directamente.
    c.read(posControllerProvider.notifier).state =
        c.read(posControllerProvider).copyWith(formasPago: [efectivo], loteId: 3);
  });

  tearDown(() {
    c.dispose();
    tmp.deleteSync(recursive: true);
  });

  PosController ctrl() => c.read(posControllerProvider.notifier);

  test('venta confirmada: muestra resultado, limpia la venta pendiente y envía un UUID', () async {
    repo.guardar.add(const VentaRespuesta(success: true, transaccionId: 55));
    await ctrl().aceptarCobro();

    final s = c.read(posControllerProvider);
    expect(s.transaccionOk?.transaccionId, 55);
    expect(s.ventaPendiente, isNull);
    expect((await store.leer(5)).venta, isNull);
    expect(repo.enviados.single['solicitudId'], isNotEmpty);
    expect((repo.enviados.single['lotePos'] as Map)['id'], 3);
  });

  test('antes de enviar, la venta queda guardada en disco (sobrevive a un cierre)', () async {
    repo.guardar.add(ApiException('sin red')); // resultado desconocido
    repo.consultas.add(ApiException('sin red')); // consulta tampoco responde
    await ctrl().aceptarCobro();

    final guardada = (await store.leer(5)).venta;
    expect(guardada, isNotNull);
    expect(guardada!.solicitudId, repo.enviados.single['solicitudId']);
    expect(c.read(posControllerProvider).ventaPendiente, isNotNull);
    expect(c.read(posControllerProvider).transaccionOk, isNull);
  });

  test('rechazo de negocio del backend (400): descarta la solicitud y no deja pendiente', () async {
    repo.guardar.add(ApiException('Existencia insuficiente', statusCode: 400));
    await ctrl().aceptarCobro();

    expect(c.read(posControllerProvider).ventaPendiente, isNull);
    expect((await store.leer(5)).venta, isNull);
    expect(c.read(posControllerProvider).transaccionOk, isNull);
  });

  test('resultado incierto + consulta confirma: se cierra la venta SIN reenviar', () async {
    repo.guardar.add(ApiException('timeout')); // no sabemos si se guardó
    repo.consultas.add(const VentaRespuesta(success: true, transaccionId: 99));
    await ctrl().aceptarCobro();

    expect(repo.enviados.length, 1, reason: 'no debe duplicar la venta');
    expect(c.read(posControllerProvider).transaccionOk?.transaccionId, 99);
    expect((await store.leer(5)).venta, isNull);
  });

  test('SOLICITUD_REUTILIZADA bloquea el reintento y conserva la venta', () async {
    repo.guardar.add(ApiException('Reutilizada', statusCode: 409, codigos: ['SOLICITUD_REUTILIZADA']));
    await ctrl().aceptarCobro();

    final s = c.read(posControllerProvider);
    expect(s.ventaBloqueada, isTrue);
    expect(s.ventaPendiente, isNotNull);
    await ctrl().reintentarPendiente();
    expect(repo.enviados.length, 1, reason: 'bloqueada: no se reenvía');
  });

  test('reintentar usa EXACTAMENTE el mismo UUID y cuerpo', () async {
    repo.guardar.add(ApiException('sin red', statusCode: 503));
    repo.consultas.add(ApiException('sin red', statusCode: 503));
    await ctrl().aceptarCobro();
    repo.guardar.add(const VentaRespuesta(success: true, transaccionId: 12));
    await ctrl().reintentarPendiente();

    expect(repo.enviados.length, 2);
    expect(repo.enviados[1], repo.enviados[0]);
    expect(c.read(posControllerProvider).transaccionOk?.transaccionId, 12);
  });

  test('con una venta pendiente no se puede iniciar otro cobro', () async {
    repo.guardar.add(ApiException('sin red', statusCode: 503));
    repo.consultas.add(ApiException('sin red', statusCode: 503));
    await ctrl().aceptarCobro();

    expect(await ctrl().abrirCobro(), isFalse);
    repo.consultas.add(ApiException('sin red', statusCode: 503));
    await ctrl().aceptarCobro();
    expect(repo.enviados.length, 1, reason: 'no se genera un segundo UUID');
  });

  test('cerrar la venta deja el POS listo para la siguiente', () async {
    repo.guardar.add(const VentaRespuesta(success: true, transaccionId: 1));
    await ctrl().aceptarCobro();
    ctrl().cerrarTransaccionOk();

    final s = c.read(posControllerProvider);
    expect(s.lineas, isEmpty);
    expect(s.transaccionOk, isNull);
    expect(s.formasPago.every((f) => f.total == 0), isTrue);
  });

  test('una venta pendiente guardada en disco se restaura al reabrir la app', () async {
    final v = VentaPendiente(usuarioId: 5, solicitudId: 'abc', body: {'solicitudId': 'abc'});
    await store.guardar(v);
    await ctrl().restaurarPendiente();
    expect(c.read(posControllerProvider).ventaPendiente?.solicitudId, 'abc');
  });

  test('un archivo corrupto no se ignora: avisa y no pierde el rastro', () async {
    Directory(p.join(tmp.path, 'pendientes')).createSync();
    File(p.join(tmp.path, 'pendientes', 'venta-solicitud.5.json')).writeAsStringSync('{roto');
    final r = await store.leer(5);
    expect(r.corrupto, isTrue);
    await ctrl().restaurarPendiente();
    expect(c.read(posControllerProvider).ventaMensaje, contains('No se pudo leer'));
  });
}
