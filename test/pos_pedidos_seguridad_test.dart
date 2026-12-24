import 'package:cloudrsdesktop/core/network/api_exception.dart';
import 'package:cloudrsdesktop/core/network/session.dart';
import 'package:cloudrsdesktop/features/auth/auth_controller.dart';
import 'package:cloudrsdesktop/features/pos/application/pedidos_web_logic.dart';
import 'package:cloudrsdesktop/features/pos/application/pos_controller.dart';
import 'package:cloudrsdesktop/features/pos/data/pedidos_web_models.dart';
import 'package:cloudrsdesktop/features/pos/data/pos_models.dart';
import 'package:cloudrsdesktop/features/pos/data/pos_repository.dart';
import 'package:cloudrsdesktop/features/pos/presentation/dialogs/seguridad_dialogs.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repo extends PosRepository {
  _Repo() : super(Dio());
  final respuestas = <Object>[];
  final enviados = <Map<String, dynamic>>[];
  final serie = <int, bool?>{};

  @override
  Future<RespuestaApi<VentaPedidoResultado>> procesarVentaPedidoWeb(Map<String, dynamic> body) async {
    enviados.add(body);
    final r = respuestas.removeAt(0);
    if (r is ApiException) throw r;
    return r as RespuestaApi<VentaPedidoResultado>;
  }

  @override
  Future<bool?> requiereSerie(int articuloId) async => serie[articuloId];
}

PedidoDetalle pedido({int formaPago = FormaPagoPedido.efectivo, List<PedidoItem>? items}) => PedidoDetalle(
      id: 9,
      numeroOrden: 'W-9',
      total: 115,
      formaPago: formaPago,
      detalles: items ?? const [PedidoItem(ordenOnlineDetalleId: 1, articuloId: 5, cantidad: 2, descripcionArticulo: 'Cel')],
    );

SerieDisponible s(int id, [String? n]) => SerieDisponible(articuloSerieId: id, numeroSerie: n ?? 'SN$id');

class _Admin extends AuthController {
  @override
  AuthState build() => const AuthState(usuario: Usuario(id: 1, login: 'admin'), permisos: {'seguridad.administrar'});
}

class _Cajero extends AuthController {
  @override
  AuthState build() => const AuthState(usuario: Usuario(id: 2, login: 'caja'), permisos: {'pos.acceder'});
}

void main() {
  group('pedidos web: modelos', () {
    test('transiciones de estado permitidas', () {
      expect(EstadoPedido.permitidos(EstadoPedido.pendiente), [1, 4, 5]);
      expect(EstadoPedido.permitidos(EstadoPedido.preparando), [2, 4]);
      expect(EstadoPedido.permitidos(EstadoPedido.listaParaRecoger), [3, 4]);
      expect(EstadoPedido.permitidos(EstadoPedido.entregada), isEmpty);
      expect(EstadoPedido.permitidos(EstadoPedido.expirada), isEmpty);
    });

    test('cambiaEstado respeta lo que informe el backend', () {
      expect(pedido().cambiaEstado, isTrue); // pendiente
      final cerrado = PedidoDetalle.fromJson({'id': 1, 'estado': 0, 'puedeCambiarEstado': false});
      expect(cerrado.cambiaEstado, isFalse);
    });

    test('parsea el detalle', () {
      final d = PedidoDetalle.fromJson({
        'id': 3,
        'numeroOrden': 'W-3',
        'estado': 0,
        'total': 50,
        'formaPago': 4,
        'metodoEntrega': 2,
        'direccion': {'municipio': 'SPS'},
        'detalles': [
          {'ordenOnlineDetalleId': 7, 'articuloId': 2, 'cantidad': 1, 'requiereSerie': true}
        ],
        'pagos': [
          {'proveedor': 'TodoPago', 'monto': 50}
        ],
      });
      expect(d.direccion?.municipio, 'SPS');
      expect(d.detalles.single.requiereSerie, isTrue);
      expect(d.pagos.single.proveedor, 'TodoPago');
    });
  });

  group('pedidos web: efectivo y series', () {
    test('efectivo válido solo si cubre el total', () {
      expect(PedidosWebLogic.efectivoValido(115, 100), isFalse);
      expect(PedidosWebLogic.efectivoValido(115, 0), isFalse);
      expect(PedidosWebLogic.efectivoValido(115, 115), isTrue);
      expect(PedidosWebLogic.cambioEfectivo(115, 200), 85);
      expect(PedidosWebLogic.cambioEfectivo(115, 100), 0);
    });

    test('validación de series por línea', () {
      final l = LineaSeriesPedido(detalleId: 1, articuloId: 5, descripcion: 'Cel', cantidad: 2);
      expect(PedidosWebLogic.errorSeries([l]), contains('0 de 2'));
      l.series = [s(1), s(2)];
      expect(PedidosWebLogic.errorSeries([l]), isNull);
      l.series[0].invalidada = true;
      expect(PedidosWebLogic.errorSeries([l]), contains('Revise las unidades'));
      l.series[0].invalidada = false;

      final otra = LineaSeriesPedido(detalleId: 2, articuloId: 5, descripcion: 'Cel', cantidad: 1)..series = [s(2)];
      expect(PedidosWebLogic.errorSeries([l, otra]), contains('repetir'));

      final fraccion = LineaSeriesPedido(detalleId: 3, articuloId: 6, descripcion: 'X', cantidad: 1.5);
      expect(PedidosWebLogic.errorSeries([fraccion]), contains('entero positivo'));
    });

    test('envía una entrada por detalle con sus ids', () {
      final l = LineaSeriesPedido(detalleId: 4, articuloId: 5, descripcion: 'Cel', cantidad: 2)..series = [s(7), s(8)];
      expect(PedidosWebLogic.seriesParaEnvio([l]), [
        {'ordenOnlineDetalleId': 4, 'articuloSerieIds': [7, 8]}
      ]);
    });

    test('verificarSeries: indicador del pedido, seguimiento y error de consulta', () async {
      final repo = _Repo();
      final logic = PedidosWebLogic(repo);
      PedidoItem it(int a, {bool? serie}) => PedidoItem(ordenOnlineDetalleId: a, articuloId: a, requiereSerie: serie);

      expect(await logic.verificarSeries([it(1, serie: true)]), EstadoSeriesPedido.serializada);
      expect(await logic.verificarSeries([it(1, serie: false)]), EstadoSeriesPedido.ordinaria);
      repo.serie[2] = false;
      expect(await logic.verificarSeries([it(2)]), EstadoSeriesPedido.ordinaria);
      repo.serie[3] = true;
      expect(await logic.verificarSeries([it(2), it(3)]), EstadoSeriesPedido.serializada);
      expect(await logic.verificarSeries([it(4)]), EstadoSeriesPedido.indeterminada); // sin dato
      expect(await logic.lineasSerializadas([it(4)]), isNull);
      expect((await logic.lineasSerializadas([it(2), it(3)]))!.map((l) => l.articuloId), [3]);
    });
  });

  group('pedidos web: procesar venta', () {
    late _Repo repo;
    late PedidosWebLogic logic;
    setUp(() {
      repo = _Repo();
      logic = PedidosWebLogic(repo);
    });

    Future<ResultadoVentaPedido> procesar({PedidoDetalle? p, double monto = 120, List<Map<String, dynamic>>? series}) =>
        logic.procesarVenta(pedido: p ?? pedido(), montoRecibido: monto, usuarioId: 5, loteId: 3, login: 'caja', series: series);

    test('arma el cuerpo y reporta éxito', () async {
      repo.respuestas.add(const RespuestaApi(success: true, message: 'Listo', data: VentaPedidoResultado(transaccionId: 70)));
      final r = await procesar(series: [
        {'ordenOnlineDetalleId': 1, 'articuloSerieIds': [7, 8]}
      ]);
      expect(r.exito, isTrue);
      expect(repo.enviados.single, {
        'ordenOnlineId': 9,
        'montoRecibido': 120.0,
        'usuarioId': 5,
        'loteId': 3,
        'modificadoPor': 'caja',
        'seriesPorDetalle': [
          {'ordenOnlineDetalleId': 1, 'articuloSerieIds': [7, 8]}
        ],
      });
    });

    test('Visa exitosa incluye el número de venta en el mensaje', () async {
      repo.respuestas.add(const RespuestaApi(success: true, message: 'Ok.', data: VentaPedidoResultado(transaccionId: 71)));
      final r = await procesar(p: pedido(formaPago: FormaPagoPedido.visa), monto: 0);
      expect(r.mensaje, 'Ok. Venta: 71.');
    });

    test('"ya fue procesada" cierra el detalle', () async {
      repo.respuestas.add(const RespuestaApi<VentaPedidoResultado>(success: false, message: 'La orden ya fue procesada.'));
      final r = await procesar();
      expect(r.exito, isFalse);
      expect(r.cerrar, isTrue);
    });

    test('error con series reabre la captura (400/404/409)', () async {
      repo.respuestas.add(ApiException('Serie no disponible', statusCode: 409));
      final r = await procesar(series: [
        {'ordenOnlineDetalleId': 1, 'articuloSerieIds': [7]}
      ]);
      expect(r.reabrirSeries, isTrue);
      expect(r.mensaje, 'Serie no disponible');
    });

    test('Visa con resultado incierto (sin red o 500) manda consultar el pedido', () async {
      repo.respuestas.add(ApiException('sin red'));
      var r = await procesar(p: pedido(formaPago: FormaPagoPedido.visa), monto: 0);
      expect(r.refrescarDetalle, isTrue);
      expect(r.mensaje, contains('Consulte el estado del pedido'));

      repo.respuestas.add(ApiException('boom', statusCode: 500));
      r = await procesar(p: pedido(formaPago: FormaPagoPedido.visa), monto: 0);
      expect(r.refrescarDetalle, isTrue);
    });

    test('Visa con 409 muestra el mensaje del servidor y refresca', () async {
      repo.respuestas.add(ApiException('Estado no válido', statusCode: 409));
      final r = await procesar(p: pedido(formaPago: FormaPagoPedido.visa), monto: 0);
      expect(r.mensaje, 'Estado no válido');
      expect(r.refrescarDetalle, isTrue);
    });

    test('un rechazo normal en efectivo no refresca ni reabre series', () async {
      repo.respuestas.add(ApiException('Monto insuficiente', statusCode: 400));
      final r = await procesar();
      expect((r.mensaje, r.refrescarDetalle, r.reabrirSeries, r.cerrar), ('Monto insuficiente', false, false, false));
    });
  });

  group('modo seguridad', () {
    test('solo entra quien tiene seguridad.administrar', () {
      final admin = ProviderContainer(overrides: [authControllerProvider.overrideWith(_Admin.new)]);
      addTearDown(admin.dispose);
      admin.read(posControllerProvider.notifier).alternarModoSeguridad();
      expect(admin.read(posControllerProvider).modoSeguridad, isTrue);
      admin.read(posControllerProvider.notifier).alternarModoSeguridad();
      expect(admin.read(posControllerProvider).modoSeguridad, isFalse);

      final cajero = ProviderContainer(overrides: [authControllerProvider.overrideWith(_Cajero.new)]);
      addTearDown(cajero.dispose);
      cajero.read(posControllerProvider.notifier).alternarModoSeguridad();
      expect(cajero.read(posControllerProvider).modoSeguridad, isFalse);
    });

    test('bloquear el POS sale del modo seguridad', () {
      final c = ProviderContainer(overrides: [authControllerProvider.overrideWith(_Admin.new)]);
      addTearDown(c.dispose);
      final n = c.read(posControllerProvider.notifier)..alternarModoSeguridad();
      expect(n.bloquear(), isTrue);
      expect(c.read(posControllerProvider).modoSeguridad, isFalse);
    });

    test('módulo del catálogo según el prefijo del permiso', () {
      expect(moduloDePermiso('cotizaciones.crear'), 'Cotizaciones');
      expect(moduloDePermiso('credito.cobrar'), 'Credito');
      expect(moduloDePermiso('pos.ventas.cobrar'), 'pos');
    });
  });
}
