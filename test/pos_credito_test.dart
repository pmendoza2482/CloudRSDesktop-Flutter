import 'dart:io';

import 'package:cloudrsdesktop/core/network/api_exception.dart';
import 'package:cloudrsdesktop/core/network/api_response.dart';
import 'package:cloudrsdesktop/core/network/session.dart';
import 'package:cloudrsdesktop/features/auth/auth_controller.dart';
import 'package:cloudrsdesktop/features/pos/application/credito_controller.dart';
import 'package:cloudrsdesktop/features/pos/application/pos_controller.dart';
import 'package:cloudrsdesktop/features/pos/application/pos_state.dart';
import 'package:cloudrsdesktop/features/pos/data/credito_models.dart';
import 'package:cloudrsdesktop/features/pos/data/pending_sale_store.dart';
import 'package:cloudrsdesktop/features/pos/data/pos_models.dart';
import 'package:cloudrsdesktop/features/pos/data/pos_repository.dart';
import 'package:cloudrsdesktop/features/pos/domain/cart_line.dart';
import 'package:cloudrsdesktop/features/pos/domain/venta_builder.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Auth extends AuthController {
  @override
  AuthState build() => const AuthState(
        usuario: Usuario(id: 5, login: 'cajero'),
        permisos: {
          'pos.acceder',
          'credito.vender',
          'credito.consultar',
          'credito.cobrar',
          'credito.devolver',
        },
      );
}

class _Repo extends PosRepository {
  _Repo() : super(Dio());
  CreditoCliente credito = const CreditoCliente(clienteId: 3, creditoHabilitado: true, disponible: 500);
  final enviadosVenta = <Map<String, dynamic>>[];
  final enviadosCobro = <Map<String, dynamic>>[];
  final colaCobro = <Object>[];
  final colaConsulta = <Object>[];
  final enviadosDev = <Map<String, dynamic>>[];
  List<CuentaPorCobrar> pendientes = const [CuentaPorCobrar(id: 11, transaccionId: 90, importeOriginal: 100, saldoPendiente: 100)];

  @override
  Future<ApiResponse<CreditoCliente>> creditoCliente(int id) async => ApiResponse(success: true, data: credito);

  @override
  Future<VentaRespuesta> guardarVenta(Map<String, dynamic> body) async {
    enviadosVenta.add(body);
    return const VentaRespuesta(success: true, transaccionId: 7);
  }

  @override
  Future<ApiResponse<List<SerieVentaFactura>>> seriesVenta(int id) async => const ApiResponse(success: true, data: []);

  @override
  Future<ApiResponse<PaginaCredito<CuentaPorCobrar>>> pendientesCredito(int c, int p, int s) async =>
      ApiResponse(success: true, data: PaginaCredito(items: pendientes));

  @override
  Future<RespuestaApi<CobroPrevisualizacion>> previsualizarCobro(Map<String, dynamic> body) async =>
      const RespuestaApi(success: true, data: CobroPrevisualizacion(total: 60, balanceAnterior: 100, balancePosterior: 40));

  @override
  Future<ApiResponse<List<MedioPago>>> mediosPagoCobro() async =>
      const ApiResponse(success: true, data: [MedioPago(id: 1, descripcion: 'Efectivo', permiteCambio: true)]);

  @override
  Future<RespuestaApi<CobroCredito>> confirmarCobro(Map<String, dynamic> body) async {
    enviadosCobro.add(body);
    final r = colaCobro.removeAt(0);
    if (r is ApiException) throw r;
    return r as RespuestaApi<CobroCredito>;
  }

  @override
  Future<RespuestaApi<CobroCredito>> cobroPorSolicitud(String id) async {
    final r = colaConsulta.removeAt(0);
    if (r is ApiException) throw r;
    return r as RespuestaApi<CobroCredito>;
  }

  @override
  Future<RespuestaApi<DevolucionVentaDisponible>> devolucionDisponible(int id) async => const RespuestaApi(
        success: true,
        data: DevolucionVentaDisponible(transaccionId: 90, saldoPendiente: 100, total: 100, lineas: [
          DevolucionLineaDisponible(transaccionDetalleId: 1, descripcion: 'Art', cantidad: 2, cantidadDisponible: 2, precio: 50),
        ]),
      );

  @override
  Future<RespuestaApi<DevolucionPrevisualizacion>> previsualizarDevolucion(Map<String, dynamic> body) async =>
      const RespuestaApi(success: true, data: DevolucionPrevisualizacion(total: 50, reduccionDeuda: 50, reintegro: 0));

  @override
  Future<RespuestaApi<DevolucionCredito>> confirmarDevolucion(Map<String, dynamic> body) async {
    enviadosDev.add(body);
    return const RespuestaApi(success: true, data: DevolucionCredito(id: 4, loteId: 3));
  }

  @override
  Future<ApiResponse<ArticuloPos>> articuloPorCodigo(String codigo) async => const ApiResponse(
      success: true, data: ArticuloPos(id: 1, codigo: 'A1', descripcion: 'Art', precio: 100, cantidad: 10, impuestoId: 0));
}

Future<bool> si({required String titulo, required String mensaje, String confirmar = '', String cancelar = '', bool advertencia = false}) async => true;

void main() {
  late Directory tmp;
  late _Repo repo;
  late ProviderContainer c;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('cloudrs_credito');
    repo = _Repo();
    final dirs = [Directory(tmp.path)];
    c = ProviderContainer(overrides: [
      posRepositoryProvider.overrideWithValue(repo),
      pendingSaleStoreProvider.overrideWithValue(PendingSaleStore(dirs)),
      cobroStoreProvider.overrideWithValue(PendingSaleStore(dirs, nombre: 'cobro-solicitud')),
      devolucionStoreProvider.overrideWithValue(PendingSaleStore(dirs, nombre: 'devolucion-solicitud')),
      authControllerProvider.overrideWith(_Auth.new),
    ]);
    final n = c.read(posControllerProvider.notifier);
    n.state = c.read(posControllerProvider).copyWith(
          arranque: PosArranque.listo,
          terminal: const TerminalPos(id: 4),
          loteId: 3,
          formasPago: [FormaPagoPos(id: 1, descripcion: 'Efectivo'), FormaPagoPos(id: 9, descripcion: 'Crédito', esCredito: true)],
        );
  });
  tearDown(() {
    c.dispose();
    tmp.deleteSync(recursive: true);
  });

  PosController pos() => c.read(posControllerProvider.notifier);

  test('VentaBuilder en modo crédito: un solo pago a crédito y lote coherente', () {
    final l = CartLine(articuloId: 1, codigo: 'A', descripcion: 'A', precio: 100, precioCompleto: 100, impuestoId: 0, cantidad: 2);
    l.subtotal = 200;
    l.total = 200;
    l.subtotalUnitario = 100;
    l.totalUnitario = 100;
    final b = VentaBuilder.construir(DatosVenta(
      lineas: [l],
      formasPago: [FormaPagoPos(id: 1, descripcion: 'Efectivo', total: 50)], // se ignora
      loteId: 3,
      usuarioId: 5,
      login: 'x',
      cliente: const Cliente(id: 3, numeroCuenta: 'C'),
      idRecuperacion: 8,
      formaPagoCredito: FormaPagoPos(id: 9, descripcion: 'Crédito', esCredito: true),
    ));
    final pagos = b['formaPagoIngreso'] as List;
    expect(pagos.length, 1);
    expect((pagos.single as Map)['formaPagoId'], 9);
    expect((pagos.single as Map)['total'], 200);
    expect((b['transaccion'] as Map)['idRecuperacion'], isNull);
    final lote = b['lotePos'] as Map;
    expect(lote['totalCobrado'], 200);
    expect(lote['totalCambio'], 0);
    expect(lote['devolucion'], 0);
  });

  test('vender a crédito exige cliente y no se mezcla con pagos', () async {
    await pos().agregarPorCodigo('A1', si);
    pos().alternarVentaCredito(); // sin cliente
    expect(c.read(posControllerProvider).ventaCreditoActiva, isFalse);

    pos().fijarCliente(const Cliente(id: 3, numeroCuenta: 'C', nombres: 'Ana'));
    c.read(posControllerProvider).formasPago.first.total = 10;
    pos().alternarVentaCredito(); // hay pagos capturados
    expect(c.read(posControllerProvider).ventaCreditoActiva, isFalse);

    c.read(posControllerProvider).formasPago.first.total = 0;
    pos().alternarVentaCredito();
    await Future<void>.delayed(Duration.zero);
    expect(c.read(posControllerProvider).ventaCreditoActiva, isTrue);
    expect(c.read(posControllerProvider).creditoCliente?.disponible, 500);
    expect(pos().puedeConfirmarCredito, isTrue);
  });

  test('venta a crédito: se envía con el medio de crédito; límite insuficiente la bloquea', () async {
    await pos().agregarPorCodigo('A1', si);
    pos().fijarCliente(const Cliente(id: 3, numeroCuenta: 'C', nombres: 'Ana'));
    repo.credito = const CreditoCliente(clienteId: 3, creditoHabilitado: true, disponible: 50);
    pos().alternarVentaCredito();
    await Future<void>.delayed(Duration.zero);
    expect(pos().puedeConfirmarCredito, isFalse);
    await pos().aceptarCobro();
    expect(repo.enviadosVenta, isEmpty);

    repo.credito = const CreditoCliente(clienteId: 3, creditoHabilitado: true, disponible: 500);
    await pos().cargarCreditoCliente();
    await pos().aceptarCobro();
    expect(repo.enviadosVenta.length, 1);
    final pagos = repo.enviadosVenta.single['formaPagoIngreso'] as List;
    expect((pagos.single as Map)['formaPagoId'], 9);
  });

  group('cobro de crédito', () {
    CobroCreditoController cobro() => c.read(cobroCreditoProvider.notifier);

    Future<void> hastaCobrar() async {
      cobro().seleccionarCliente(const Cliente(id: 3, numeroCuenta: 'C', nombres: 'Ana'));
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      cobro().cambiarMonto(repo.pendientes.first, '60');
      await cobro().aceptarSeleccion();
      await Future<void>.delayed(Duration.zero);
      final m = c.read(cobroCreditoProvider).medios.first;
      cobro().cambiarMedio(m, 100);
    }

    test('monto con más de 2 decimales o mayor al saldo es inválido', () async {
      cobro().seleccionarCliente(const Cliente(id: 3, numeroCuenta: 'C'));
      await Future<void>.delayed(Duration.zero);
      final f = repo.pendientes.first;
      cobro().cambiarMonto(f, '100.005');
      expect(cobro().filaInvalida(f), isTrue);
      cobro().cambiarMonto(f, '150');
      expect(cobro().filaInvalida(f), isTrue);
      cobro().cambiarMonto(f, '100');
      expect(cobro().filaInvalida(f), isFalse);
      expect(cobro().filaCompleta(f), isTrue);
    });

    test('flujo feliz: confirma, muestra resultado sin tocar el carrito y borra la solicitud', () async {
      await pos().agregarPorCodigo('A1', si);
      await hastaCobrar();
      repo.colaCobro.add(const RespuestaApi(success: true, data: CobroCredito(id: 1, loteId: 3, cambio: 40, formaPagoCambio: 'Efectivo')));
      await cobro().confirmar();

      expect(repo.enviadosCobro.single['loteId'], 3);
      expect((repo.enviadosCobro.single['aplicaciones'] as List).single['monto'], 60.0);
      final s = c.read(posControllerProvider);
      expect(s.transaccionOk?.mensaje, 'Abono a crédito registrado.');
      expect(s.transaccionOk?.limpiarCarrito, isFalse);
      expect(s.lineas, isNotEmpty);
      pos().cerrarTransaccionOk();
      expect(c.read(posControllerProvider).lineas, isNotEmpty, reason: 'el carrito no se descarta');
      expect(c.read(cobroCreditoProvider).solicitud.pendiente, isNull);
      expect(c.read(cobroCreditoProvider).abierto, isFalse);
    });

    test('recibido insuficiente no envía', () async {
      await hastaCobrar();
      cobro().cambiarMedio(c.read(cobroCreditoProvider).medios.first, 10);
      await cobro().confirmar();
      expect(repo.enviadosCobro, isEmpty);
    });

    test('resultado incierto: se conserva la solicitud y se confirma por consulta SIN reenviar', () async {
      await hastaCobrar();
      repo.colaCobro.add(ApiException('timeout'));
      repo.colaConsulta.add(const RespuestaApi(success: true, data: CobroCredito(id: 2, loteId: 3)));
      await cobro().confirmar();
      expect(repo.enviadosCobro.length, 1);
      expect(c.read(posControllerProvider).transaccionOk, isNotNull);
      expect(await PendingSaleStore([Directory(tmp.path)], nombre: 'cobro-solicitud').leer(5).then((r) => r.venta), isNull);
    });

    test('resultado incierto sin respuesta: queda pendiente en disco con el mismo UUID', () async {
      await hastaCobrar();
      repo.colaCobro.add(ApiException('timeout'));
      repo.colaConsulta.add(ApiException('sin red'));
      await cobro().confirmar();
      final p = c.read(cobroCreditoProvider).solicitud.pendiente!;
      expect(p.body['solicitudId'], p.solicitudId);
      final enDisco = (await PendingSaleStore([Directory(tmp.path)], nombre: 'cobro-solicitud').leer(5)).venta;
      expect(enDisco?.solicitudId, p.solicitudId);
    });

    test('COBRO_SALDO_CAMBIO regresa a las facturas y quita las saldadas', () async {
      await hastaCobrar();
      repo.pendientes = const []; // la factura ya no tiene saldo
      repo.colaCobro.add(const RespuestaApi<CobroCredito>(success: false, message: 'saldo cambió', codigos: ['COBRO_SALDO_CAMBIO']));
      await cobro().confirmar();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      final s = c.read(cobroCreditoProvider);
      expect(s.paso, PasoCobro.facturas);
      expect(s.seleccion, isEmpty);
      expect(s.solicitud.pendiente, isNull);
    });

    test('COBRO_SOLICITUD_REUTILIZADA bloquea y conserva la solicitud', () async {
      await hastaCobrar();
      repo.colaCobro.add(const RespuestaApi<CobroCredito>(success: false, codigos: ['COBRO_SOLICITUD_REUTILIZADA']));
      await cobro().confirmar();
      final e = c.read(cobroCreditoProvider).solicitud;
      expect(e.bloqueada, isTrue);
      expect(e.pendiente, isNotNull);
    });
  });

  group('devolución de crédito', () {
    DevolucionCreditoController dev() => c.read(devolucionCreditoProvider.notifier);

    test('flujo completo: selección → previsualizar → confirmar con motivo', () async {
      dev().abrir();
      await dev().consultar(90);
      final l = c.read(devolucionCreditoProvider).disponible!.lineas.first;
      expect(dev().puedePrevisualizar, isFalse);
      dev().alternarLinea(l, true);
      dev().cambiarCantidad(l, '3'); // excede lo disponible
      expect(dev().lineaInvalida(l), isTrue);
      expect(dev().puedePrevisualizar, isFalse);
      dev().cambiarCantidad(l, '1');
      expect(dev().puedePrevisualizar, isTrue);

      await dev().aceptarSeleccion();
      expect(c.read(devolucionCreditoProvider).paso, PasoDev.confirmar);
      await dev().confirmar('xx'); // motivo muy corto
      expect(repo.enviadosDev, isEmpty);
      await dev().confirmar('Producto defectuoso');
      expect(repo.enviadosDev.single['motivo'], 'Producto defectuoso');
      expect(repo.enviadosDev.single['transaccionId'], 90);
      expect(repo.enviadosDev.single['loteId'], 3);
      expect(repo.enviadosDev.single['formaPagoReintegroId'], isNull);
      expect(c.read(posControllerProvider).transaccionOk?.mensaje, 'Devolución de venta a crédito registrada.');
    });

    test('sin selección ni envío muestra error y no previsualiza', () async {
      dev().abrir();
      await dev().consultar(90);
      await dev().aceptarSeleccion();
      expect(c.read(devolucionCreditoProvider).error, isNotEmpty);
      expect(c.read(devolucionCreditoProvider).paso, PasoDev.seleccion);
    });
  });
}
