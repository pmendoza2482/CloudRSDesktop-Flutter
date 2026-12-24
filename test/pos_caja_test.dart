import 'dart:io';

import 'package:cloudrsdesktop/core/network/api_response.dart';
import 'package:cloudrsdesktop/core/network/session.dart';
import 'package:cloudrsdesktop/features/auth/auth_controller.dart';
import 'package:cloudrsdesktop/features/pos/application/pos_controller.dart';
import 'package:cloudrsdesktop/features/pos/application/pos_state.dart';
import 'package:cloudrsdesktop/features/pos/data/pending_sale_store.dart';
import 'package:cloudrsdesktop/features/pos/data/pos_models.dart';
import 'package:cloudrsdesktop/features/pos/data/pos_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Auth extends AuthController {
  @override
  AuthState build() => const AuthState(
        usuario: Usuario(id: 5, login: 'cajero'),
        permisos: {'pos.acceder', 'pos.caja.abrir', 'pos.caja.cerrar', 'pos.caja.generarZ', 'pos.movimientos.ver'},
      );
}

class _AuthSinCaja extends AuthController {
  @override
  AuthState build() => const AuthState(usuario: Usuario(id: 5, login: 'cajero'), permisos: {'pos.acceder'});
}

class _Repo extends PosRepository {
  _Repo() : super(Dio());

  LoteTotales totales = const LoteTotales(totalApertura: 100, totalCierre: 50);
  final llamadas = <String>[];
  Map<String, dynamic>? desembolso;

  @override
  Future<ApiResponse<LoteTotales>> totalesLote(int loteId) async {
    llamadas.add('totales');
    return ApiResponse(success: true, data: totales);
  }

  @override
  Future<ApiResponse<bool>> actualizarTotalApertura(int loteId, double total) async {
    llamadas.add('apertura:$total');
    totales = LoteTotales(totalApertura: total, totalCierre: totales.totalCierre);
    return const ApiResponse(success: true, data: true);
  }

  @override
  Future<ApiResponse<bool>> actualizarTotalCierre(int loteId, double total) async {
    llamadas.add('cierre:$total');
    totales = LoteTotales(totalApertura: totales.totalApertura, totalCierre: total);
    return const ApiResponse(success: true, data: true);
  }

  @override
  Future<ApiResponse<int>> crearLote(int terminalId, int usuarioId) async {
    llamadas.add('crear:$terminalId:$usuarioId');
    return const ApiResponse(success: true, data: 77);
  }

  @override
  Future<ApiResponse<List<FormaPagoPos>>> formasPago() async => ApiResponse(
        success: true,
        data: [
          FormaPagoPos(id: 9, descripcion: 'Crédito', esCredito: true),
          FormaPagoPos(id: 1, descripcion: 'Efectivo'),
        ],
      );

  @override
  Future<ApiResponse<int>> guardarDesembolso(Map<String, dynamic> body) async {
    desembolso = body;
    return const ApiResponse(success: true, data: 1);
  }
}

void main() {
  late Directory tmp;
  late _Repo repo;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('cloudrs_caja');
    repo = _Repo();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  ProviderContainer crear({bool conPermisos = true}) {
    final c = ProviderContainer(overrides: [
      posRepositoryProvider.overrideWithValue(repo),
      pendingSaleStoreProvider.overrideWithValue(PendingSaleStore([Directory(tmp.path)])),
      authControllerProvider.overrideWith(conPermisos ? _Auth.new : _AuthSinCaja.new),
    ]);
    addTearDown(c.dispose);
    final n = c.read(posControllerProvider.notifier);
    n.state = c.read(posControllerProvider).copyWith(
          arranque: PosArranque.listo,
          terminal: const TerminalPos(id: 4),
          loteId: 3,
        );
    return c;
  }

  Future<bool> si({required String titulo, required String mensaje, String confirmar = '', String cancelar = '', bool advertencia = false}) async => true;
  Future<bool> no({required String titulo, required String mensaje, String confirmar = '', String cancelar = '', bool advertencia = false}) async => false;

  test('cierre con totales completos: confirma y crea el lote nuevo', () async {
    final c = crear();
    final ok = await c.read(posControllerProvider.notifier).ejecutarLote(
          cierre: true,
          ingresarCantidad: (_) async => fail('no debe pedir cantidades'),
          confirmar: si,
        );
    expect(ok, isTrue);
    expect(c.read(posControllerProvider).loteId, 77);
    expect(repo.llamadas, ['totales', 'crear:4:5']);
  });

  test('cierre sin apertura: si el usuario la ingresa, se re-verifica antes de cerrar', () async {
    repo.totales = const LoteTotales(totalApertura: 0, totalCierre: 50);
    final c = crear();
    final ctrl = c.read(posControllerProvider.notifier);
    final ok = await ctrl.ejecutarLote(
      cierre: true,
      ingresarCantidad: (ap) => ctrl.guardarCantidadLote(apertura: ap, total: 200),
      confirmar: si,
    );
    expect(ok, isTrue);
    expect(repo.llamadas, ['totales', 'apertura:200.0', 'totales', 'crear:4:5']);
  });

  test('cierre: cancelar el diálogo de cantidades aborta el cierre', () async {
    repo.totales = const LoteTotales(totalApertura: 0, totalCierre: 0);
    final c = crear();
    final ok = await c.read(posControllerProvider.notifier).ejecutarLote(
          cierre: true,
          ingresarCantidad: (_) async => false,
          confirmar: si,
        );
    expect(ok, isFalse);
    expect(repo.llamadas.where((l) => l.startsWith('crear')), isEmpty);
  });

  test('cierre: responder "No" a ingresar cantidades continúa con el cierre', () async {
    repo.totales = const LoteTotales(totalApertura: 0, totalCierre: 0);
    final c = crear();
    var preguntas = 0;
    final ok = await c.read(posControllerProvider.notifier).ejecutarLote(
          cierre: true,
          ingresarCantidad: (_) async => fail('no debe abrir el diálogo'),
          confirmar: ({required titulo, required mensaje, confirmar = '', cancelar = '', advertencia = false}) async {
            preguntas++;
            // Las dos preguntas de cantidades -> No; la última (¿generar cierre?) -> Sí.
            return titulo == 'Confirmar';
          },
        );
    expect(ok, isTrue);
    expect(preguntas, 3);
  });

  test('no confirmar el cierre no crea lote', () async {
    final c = crear();
    final ok = await c.read(posControllerProvider.notifier).ejecutarLote(
          cierre: true, ingresarCantidad: (_) async => true, confirmar: no);
    expect(ok, isFalse);
    expect(repo.llamadas.where((l) => l.startsWith('crear')), isEmpty);
  });

  test('sin permiso generarZ / abrir no se ejecuta nada', () async {
    final c = crear(conPermisos: false);
    final ctrl = c.read(posControllerProvider.notifier);
    expect(await ctrl.ejecutarLote(cierre: true, ingresarCantidad: (_) async => true, confirmar: si), isFalse);
    expect(await ctrl.ejecutarLote(cierre: false, ingresarCantidad: (_) async => true, confirmar: si), isFalse);
    expect(await ctrl.guardarCantidadLote(apertura: true, total: 1), isFalse);
    expect(repo.llamadas, isEmpty);
  });

  test('movimiento: el cobro se prellena con la forma de pago no crédito y guarda el desembolso', () async {
    final c = crear();
    final ctrl = c.read(posControllerProvider.notifier);
    ctrl.iniciarMovimiento(2);
    expect(c.read(posControllerProvider).tituloHeader, 'Gasto');
    ctrl.actualizarMovimiento(c.read(posControllerProvider).movimiento!.copyWith(
        monto: 150, beneficiario: 'Proveedor', comentario: 'Taxi', flujoCajaTipoId: 8, motivoDescripcion: 'Transporte'));

    expect(await ctrl.abrirCobroMovimiento(), isTrue);
    final fps = c.read(posControllerProvider).formasPago;
    expect(fps.firstWhere((f) => f.esCredito).total, 0);
    expect(fps.firstWhere((f) => !f.esCredito).total, 150);

    await ctrl.aceptarCobro();
    expect(repo.desembolso, {
      'tipo': 2,
      'loteId': 3,
      'monto': 150.0,
      'formaPago': 'Efectivo',
      'comentario': 'Taxi',
      'beneficiario': 'Proveedor',
      'flujoCajaTipoId': 8,
      'motivoDescripcion': 'Transporte',
      'usuarioId': 5,
    });
    final s = c.read(posControllerProvider);
    expect(s.movimiento, isNull);
    expect(s.tituloHeader, 'Ventas');
    expect(s.lineas, isEmpty);
  });

  test('movimiento sin motivo no se envía; cancelar restablece el título', () async {
    final c = crear();
    final ctrl = c.read(posControllerProvider.notifier);
    ctrl.iniciarMovimiento(1);
    expect(c.read(posControllerProvider).tituloHeader, 'Retirar Efectivo');
    await ctrl.aceptarCobro();
    expect(repo.desembolso, isNull);
    ctrl.cancelarMovimiento();
    expect(c.read(posControllerProvider).tituloHeader, 'Ventas');
    expect(c.read(posControllerProvider).esMovimiento, isFalse);
  });

  test('bloquear / desbloquear', () {
    final c = crear();
    final ctrl = c.read(posControllerProvider.notifier);
    expect(ctrl.bloquear(), isTrue);
    expect(c.read(posControllerProvider).bloqueado, isTrue);
    ctrl.desbloquear();
    expect(c.read(posControllerProvider).bloqueado, isFalse);
  });

  test('no se puede bloquear con una venta en proceso', () {
    final c = crear();
    final n = c.read(posControllerProvider.notifier);
    n.state = c.read(posControllerProvider).copyWith(guardandoVenta: true);
    expect(n.bloquear(), isFalse);
  });

  test('MovimientoCaja.toRequest', () {
    const m = MovimientoCaja(tipo: 1, monto: 10, comentario: 'x');
    expect(m.toRequest(2, 3)['usuarioId'], 3);
    expect(m.titulo, 'Retirar Efectivo');
  });
}
