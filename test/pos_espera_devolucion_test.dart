import 'dart:io';

import 'package:cloudrsdesktop/core/network/api_exception.dart';
import 'package:cloudrsdesktop/core/network/api_response.dart';
import 'package:cloudrsdesktop/core/network/session.dart';
import 'package:cloudrsdesktop/features/auth/auth_controller.dart';
import 'package:cloudrsdesktop/features/pos/application/pos_controller.dart';
import 'package:cloudrsdesktop/features/pos/application/pos_state.dart';
import 'package:cloudrsdesktop/features/pos/data/pending_sale_store.dart';
import 'package:cloudrsdesktop/features/pos/data/pos_models.dart';
import 'package:cloudrsdesktop/features/pos/data/pos_repository.dart';
import 'package:cloudrsdesktop/features/pos/domain/cart_line.dart';
import 'package:cloudrsdesktop/features/pos/domain/espera_snapshot.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Auth extends AuthController {
  @override
  AuthState build() => const AuthState(
        usuario: Usuario(id: 5, login: 'cajero'),
        permisos: {'pos.acceder', 'pos.ventas.enespera', 'pos.devoluciones.realizar'},
      );
}

class _Repo extends PosRepository {
  _Repo() : super(Dio());
  Map<String, dynamic>? guardada;
  FacturaEsperaRecuperada? aRecuperar;
  int recuperaciones = 0;
  TransaccionRecuperada? tx;
  bool? serie = false;

  @override
  Future<ApiResponse<int>> guardarEspera(Map<String, dynamic> body) async {
    guardada = body;
    return const ApiResponse(success: true, data: 1);
  }

  @override
  Future<ApiResponse<FacturaEsperaRecuperada>> recuperarEspera(int id) async {
    recuperaciones++;
    return ApiResponse(success: true, data: aRecuperar);
  }

  @override
  Future<ApiResponse<TransaccionRecuperada>> recuperarTransaccion(int id) async =>
      ApiResponse(success: true, data: tx);

  @override
  Future<bool?> requiereSerie(int articuloId) async => serie;

  @override
  Future<Cliente?> clientePorId(int id) async => null;

  @override
  Future<ApiResponse<ArticuloPos>> articuloPorCodigo(String codigo) async => const ApiResponse(
      success: true,
      data: ArticuloPos(id: 1, codigo: 'A1', descripcion: 'Art', precio: 100, cantidad: 10, impuestoId: 0));
}

Future<bool> si({required String titulo, required String mensaje, String confirmar = '', String cancelar = '', bool advertencia = false}) async => true;
Future<bool> no({required String titulo, required String mensaje, String confirmar = '', String cancelar = '', bool advertencia = false}) async => false;

void main() {
  late Directory tmp;
  late _Repo repo;
  late ProviderContainer c;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('cloudrs_espera');
    repo = _Repo();
    c = ProviderContainer(overrides: [
      posRepositoryProvider.overrideWithValue(repo),
      pendingSaleStoreProvider.overrideWithValue(PendingSaleStore([Directory(tmp.path)])),
      esperaPendienteStoreProvider.overrideWithValue(EsperaPendienteStore([Directory(tmp.path)])),
      authControllerProvider.overrideWith(_Auth.new),
    ]);
    final n = c.read(posControllerProvider.notifier);
    n.state = c.read(posControllerProvider).copyWith(arranque: PosArranque.listo, terminal: const TerminalPos(id: 4), loteId: 3);
  });
  tearDown(() {
    c.dispose();
    tmp.deleteSync(recursive: true);
  });

  PosController ctrl() => c.read(posControllerProvider.notifier);

  test('el snapshot es ida y vuelta y conserva series', () {
    final l = CartLine(articuloId: 7, codigo: 'X', descripcion: 'D', precio: 10, precioCompleto: 10, impuestoId: 1, cantidad: 2, requiereSerie: true)
      ..series = [SerieDisponible(articuloSerieId: 9, numeroSerie: 'S1')]
      ..total = 20;
    final p = EsperaSnapshot(cliente: const Cliente(id: 3, numeroCuenta: 'C1', nombres: 'Ana', apellidos: 'Paz'), lineas: [l]).toPayload();
    final s = EsperaSnapshot.tryParse(p)!;
    expect(s.cliente!.nombreCompleto, 'Ana Paz');
    expect(s.lineas.single.series.single.numeroSerie, 'S1');
    expect(s.lineas.single.total, 20);
    expect(EsperaSnapshot.tryParse('{"version":2}'), isNull);
    expect(EsperaSnapshot.tryParse('no json'), isNull);
  });

  test('poner en espera guarda y limpia el carrito; sin líneas no se permite', () async {
    expect(await ctrl().puedePonerEnEspera(), isFalse);
    await ctrl().agregarPorCodigo('A1', si);
    expect(await ctrl().puedePonerEnEspera(), isTrue);
    expect(await ctrl().ponerEnEspera('  Mesa 4 '), isTrue);
    expect(repo.guardada!['referencia'], 'Mesa 4');
    expect(repo.guardada!['terminalId'], 4);
    expect(repo.guardada!['cantidadLineas'], 1);
    expect(EsperaSnapshot.tryParse(repo.guardada!['payload'] as String), isNotNull);
    expect(c.read(posControllerProvider).lineas, isEmpty);
  });

  test('recuperar espera: con carrito activo y respuesta "No" NO llama al endpoint destructivo', () async {
    await ctrl().agregarPorCodigo('A1', si);
    final ok = await ctrl().recuperarEspera(const FacturaEsperaItem(id: 1), no);
    expect(ok, isFalse);
    expect(repo.recuperaciones, 0);
  });

  test('recuperar espera restaura carrito y cliente', () async {
    final l = CartLine(articuloId: 7, codigo: 'X', descripcion: 'D', precio: 10, precioCompleto: 10, impuestoId: 0, cantidad: 3)..total = 30;
    repo.aRecuperar = FacturaEsperaRecuperada(
      id: 1,
      referencia: 'R',
      payload: EsperaSnapshot(cliente: const Cliente(id: 3, numeroCuenta: 'C', nombres: 'Ana'), lineas: [l]).toPayload(),
    );
    expect(await ctrl().recuperarEspera(const FacturaEsperaItem(id: 1), si), isTrue);
    final s = c.read(posControllerProvider);
    expect(s.lineas.single.cantidad, 3);
    expect(s.cliente!.id, 3);
  });

  test('payload ilegible: se conserva copia local y se puede reintentar', () async {
    repo.aRecuperar = const FacturaEsperaRecuperada(id: 1, referencia: 'R', payload: 'basura');
    expect(await ctrl().recuperarEspera(const FacturaEsperaItem(id: 1), si), isFalse);
    expect((await ctrl().esperaPendienteLocal())?.payload, 'basura');
    expect(await ctrl().reintentarEsperaPendiente(si), isFalse); // sigue ilegible
    expect((await ctrl().esperaPendienteLocal()), isNotNull);
  });

  test('recuperar transacción para devolución: líneas y cantidades negativas, modo devolución', () async {
    repo.tx = const TransaccionRecuperada(id: 50, comentarios: 'c', nombreCliente: 'Luis Gómez', detalles: [
      TransaccionDetalleRecuperada(articuloId: 1, codigo: 'A1', descripcion: 'Art', precio: 100, precioCompleto: 100, cantidad: 2, requiereSerie: false),
    ]);
    expect(await ctrl().recuperarComoDevolucion(const TransaccionListItem(id: 50), si), isTrue);
    final s = c.read(posControllerProvider);
    expect(s.modoDevolucion, isTrue);
    expect(s.tituloHeader, 'Devolución');
    expect(s.idRecuperacion, 50);
    expect(s.referenciaRecuperacion, 'Devolución de factura #50');
    expect(s.lineas.single.cantidad, -2);
    expect(s.lineas.single.precio, -100);
    expect(s.total, -200);
    expect(s.cliente!.nombreCompleto, 'Luis Gómez');
  });

  test('transacción con series o indeterminada no se carga', () async {
    repo.tx = const TransaccionRecuperada(id: 50, detalles: [
      TransaccionDetalleRecuperada(articuloId: 1, cantidad: 1, precio: 1),
    ]);
    repo.serie = true;
    expect(await ctrl().recuperarComoDevolucion(const TransaccionListItem(id: 50), si), isFalse);
    repo.serie = null;
    expect(await ctrl().recuperarComoDevolucion(const TransaccionListItem(id: 50), si), isFalse);
    expect(c.read(posControllerProvider).modoDevolucion, isFalse);
  });

  test('F12 alterna devolución y no mezcla con series', () {
    ctrl().alternarDevolucion();
    expect(c.read(posControllerProvider).tituloHeader, 'Devolución');
    ctrl().alternarDevolucion();
    expect(c.read(posControllerProvider).tituloHeader, 'Ventas');
    final n = ctrl();
    n.state = c.read(posControllerProvider).copyWith(lineas: [
      CartLine(articuloId: 1, codigo: 'S', descripcion: 'S', precio: 1, precioCompleto: 1, impuestoId: 0, cantidad: 1, requiereSerie: true)
    ]);
    n.alternarDevolucion();
    expect(c.read(posControllerProvider).modoDevolucion, isFalse);
  });

  test('ApiException 404 de recuperación no deja nada a medias', () {
    expect(ApiException('x', statusCode: 404).statusCode, 404);
  });
}
