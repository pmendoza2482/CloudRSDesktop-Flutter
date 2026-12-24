import 'dart:io';

import 'package:cloudrsdesktop/core/network/api_exception.dart';
import 'package:cloudrsdesktop/core/network/api_response.dart';
import 'package:cloudrsdesktop/core/network/session.dart';
import 'package:cloudrsdesktop/features/auth/auth_controller.dart';
import 'package:cloudrsdesktop/features/pos/application/pos_controller.dart';
import 'package:cloudrsdesktop/features/pos/application/pos_state.dart';
import 'package:cloudrsdesktop/features/pos/data/cotizacion_models.dart';
import 'package:cloudrsdesktop/features/pos/data/pending_sale_store.dart';
import 'package:cloudrsdesktop/features/pos/data/pos_models.dart';
import 'package:cloudrsdesktop/features/pos/data/pos_repository.dart';
import 'package:cloudrsdesktop/features/pos/domain/cotizacion_pos.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// 2 x L100 (precio lista L120) con 15 % de impuesto: subtotal 200, impuesto 30, total 230.
Map<String, dynamic> cotizacionJson({double total = 230, bool conCalculo = true}) => {
      'id': 41,
      'numero': 'COT-0041',
      'fechaUtc': '2030-01-01T10:00:00Z',
      'venceUtc': '2030-01-08T10:00:00Z',
      'estado': 'Emitida',
      'clienteId': 9,
      'nombreCliente': 'Ana Pérez',
      'subtotal': 200,
      'descuento': 40,
      'impuestos': 30,
      'total': total,
      'impuestoTotalPos': [
        {'impuestoId': 1, 'total': 30}
      ],
      'detalles': [
        {
          'renglon': 1,
          'articuloId': 1,
          'codigo': 'A1',
          'descripcion': 'Art',
          'cantidad': 2,
          'precioCompleto': 120,
          'precio': 100,
          'impuestoId': 1,
          'subtotal': 200,
          'descuento': 40,
          'impuesto': 30,
          'total': 230,
          if (conCalculo)
            'calculoPos': {
              'subtotalUnitario': 100,
              'impuestoUnitario': 15,
              'totalUnitario': 115,
              'impuestoSobreVentas': 30,
            },
        }
      ],
    };

CotizacionRecuperada revision({bool puede = true, double total = 230, bool conCalculo = true}) =>
    CotizacionRecuperada.fromJson({
      'cotizacion': cotizacionJson(total: total, conCalculo: conCalculo),
      'estadoEfectivo': 'Emitida',
      'puedeConvertirse': puede,
      'inventarioConsultadoUtc': '2030-01-02T10:00:00Z',
      'disponibilidad': [
        {
          'renglon': 1,
          'articuloId': 1,
          'cantidadSolicitadaArticulo': 2,
          'cantidadDisponible': 10,
          'cantidadFaltante': 0,
          'hayInventarioDisponible': true,
          'requiereSerie': false,
        }
      ],
    });

class _Auth extends AuthController {
  @override
  AuthState build() => const AuthState(
        usuario: Usuario(id: 5, login: 'cajero'),
        permisos: {'pos.acceder', 'pos.ventas.cobrar', 'cotizaciones.consultar', 'cotizaciones.convertir', 'cotizaciones.crear'},
      );
}

class _Repo extends PosRepository {
  _Repo() : super(Dio());
  CotizacionRecuperada rev = revision();
  final guardar = <Object>[];
  final enviados = <Map<String, dynamic>>[];
  int recuperaciones = 0;
  bool sinCosto = false;

  @override
  Future<RespuestaApi<CotizacionRecuperada>> recuperarCotizacion(int id) async {
    recuperaciones++;
    return RespuestaApi(success: true, data: rev);
  }

  @override
  Future<ApiResponse<ArticuloPos>> articuloPorCodigo(String codigo) async => ApiResponse(
      success: true,
      data: ArticuloPos(
          id: 1, codigo: 'A1', descripcion: 'Art', precio: 100, cantidad: 10, costo: sinCosto ? null : 60, impuestoId: 1));

  @override
  Future<ApiResponse<List<FormaPagoPos>>> formasPago() async =>
      ApiResponse(success: true, data: [FormaPagoPos(id: 1, descripcion: 'Efectivo')]);

  @override
  Future<VentaRespuesta> guardarVenta(Map<String, dynamic> body) async {
    enviados.add(body);
    final r = guardar.removeAt(0);
    if (r is ApiException) throw r;
    return r as VentaRespuesta;
  }

  @override
  Future<VentaRespuesta> ventaPorSolicitud(String id) async => throw ApiException('sin dato', statusCode: 404);

  @override
  Future<ApiResponse<List<SerieVentaFactura>>> seriesVenta(int id) async => const ApiResponse(success: true, data: []);

  @override
  Future<ApiResponse<Pagina<SerieDisponible>>> seriesDisponibles(int a,
          {String? numeroSerie, int page = 1, int size = 20, int? ordenOnlineId}) async =>
      const ApiResponse(success: true, data: Pagina(items: []));
}

Future<bool> si({required String titulo, required String mensaje, String confirmar = '', String cancelar = '', bool advertencia = false}) async => true;
Future<bool> no({required String titulo, required String mensaje, String confirmar = '', String cancelar = '', bool advertencia = false}) async => false;

void main() {
  group('validación fiscal y adaptación', () {
    test('una cotización coherente no tiene conflictos', () {
      expect(validarFiscalCotizacion(revision().cotizacion), isEmpty);
    });

    test('sin calculoPos es incompatible con el POS', () {
      final c = revision(conCalculo: false).cotizacion;
      expect(validarFiscalCotizacion(c).any((m) => m.contains('calculoPos')), isTrue);
    });

    test('totales que no cuadran con los renglones se detectan', () {
      final c = revision(total: 999).cotizacion;
      expect(validarFiscalCotizacion(c).any((m) => m.contains('totales históricos')), isTrue);
    });

    test('adapta con importes históricos, costo actual y disponibilidad', () {
      final r = revision();
      final a = adaptarCotizacionPos(r, {
        1: const ArticuloPos(id: 1, codigo: 'A1', descripcion: 'Art', precio: 100, cantidad: 10, costo: 60, impuestoId: 1),
      });
      expect(a.conflictos, isEmpty);
      final l = a.lineas.single;
      expect(l.cantidad, 2);
      expect(l.precio, 100);
      expect(l.precioCompleto, 120);
      expect(l.enOferta, isTrue);
      expect(l.costo, 60);
      expect(l.existencia, 10);
      expect((l.subtotal, l.total, l.totalUnitario), (200, 230, 115));
    });

    test('sin costo operativo se reporta conflicto y no se cobra', () {
      final a = adaptarCotizacionPos(revision(), {});
      expect(a.conflictos.any((m) => m.contains('costo operativo')), isTrue);
    });

    test('resumen de disponibilidad no duplica renglones del mismo artículo', () {
      final r = CotizacionRecuperada.fromJson({
        'cotizacion': cotizacionJson(),
        'estadoEfectivo': 'Emitida',
        'puedeConvertirse': false,
        'disponibilidad': [
          {'renglon': 1, 'articuloId': 1, 'cantidadFaltante': 3, 'hayInventarioDisponible': false},
          {'renglon': 2, 'articuloId': 1, 'cantidadFaltante': 3, 'hayInventarioDisponible': false},
        ],
      });
      expect(r.resumenDisponibilidad, startsWith('1 artículos con incidencias · 3 unidades faltantes'));
    });

    test('fechas sin zona se interpretan como UTC (vencida)', () {
      final c = Cotizacion.fromJson({...cotizacionJson(), 'venceUtc': '2001-01-01T00:00:00'});
      expect(c.estadoVisible, 'Vencida');
    });
  });

  group('flujo en el POS', () {
    late Directory tmp;
    late _Repo repo;
    late ProviderContainer c;

    setUp(() {
      tmp = Directory.systemTemp.createTempSync('cloudrs_cot');
      repo = _Repo();
      c = ProviderContainer(overrides: [
        posRepositoryProvider.overrideWithValue(repo),
        pendingSaleStoreProvider.overrideWithValue(PendingSaleStore([Directory(tmp.path)])),
        authControllerProvider.overrideWith(_Auth.new),
      ]);
      final n = c.read(posControllerProvider.notifier);
      n.state = c.read(posControllerProvider).copyWith(
            arranque: PosArranque.listo,
            terminal: const TerminalPos(id: 4),
            loteId: 3,
            impuestos: {1: const ImpuestoPos(id: 1, porcentaje: 15)},
          );
    });
    tearDown(() {
      c.dispose();
      tmp.deleteSync(recursive: true);
    });

    PosController ctrl() => c.read(posControllerProvider.notifier);
    PosState st() => c.read(posControllerProvider);

    test('carga la cotización en el carrito y coincide con ella', () async {
      expect(await ctrl().cargarCotizacionPos(revision(), si), isTrue);
      expect(st().lineas, hasLength(1));
      expect(st().cotizacionPos?.cotizacion.numero, 'COT-0041');
      expect(st().cotizacionConflictos, isEmpty);
      expect(ctrl().cotizacionCoincide, isTrue);
      expect(ctrl().cotizacionModificada, isFalse);
      expect(st().total, 230);
    });

    test('si el usuario rechaza reemplazar el carrito, no se carga nada', () async {
      await ctrl().agregarPorCodigo('A1', si);
      final antes = st().lineas.length;
      expect(await ctrl().cargarCotizacionPos(revision(), no), isFalse);
      expect(st().cotizacionPos, isNull);
      expect(st().lineas, hasLength(antes));
      expect(repo.recuperaciones, 0);
    });

    test('editar el carrito la marca como modificada (venta ordinaria)', () async {
      await ctrl().cargarCotizacionPos(revision(), si);
      await ctrl().setCantidad(st().lineas.first, 3, si);
      expect(ctrl().cotizacionModificada, isTrue);
    });

    test('la venta convierte la cotización: cotizacionId y totales del documento', () async {
      await ctrl().cargarCotizacionPos(revision(), si);
      expect(await ctrl().abrirCobro(), isTrue);
      ctrl().setImporteFormaPago(st().formasPago.first, 230);
      repo.guardar.add(const VentaRespuesta(success: true, transaccionId: 77));
      await ctrl().aceptarCobro();

      final body = repo.enviados.single;
      expect(body['cotizacionId'], 41);
      final t = body['transaccion'] as Map;
      expect((t['clienteId'], t['nombreCliente'], t['total'], t['totalImpuestos']), (9, 'Ana Pérez', 230, 30));
      expect((body['lotePos'] as Map)['conteoClientes'], 1);
      expect(st().transaccionOk?.transaccionId, 77);

      ctrl().cerrarTransaccionOk();
      expect(st().cotizacionPos, isNull);
      expect(st().lineas, isEmpty);
    });

    test('con el carrito modificado la venta NO envía cotizacionId', () async {
      await ctrl().cargarCotizacionPos(revision(), si);
      await ctrl().setCantidad(st().lineas.first, 3, si);
      expect(await ctrl().abrirCobro(), isTrue);
      ctrl().setImporteFormaPago(st().formasPago.first, st().total);
      repo.guardar.add(const VentaRespuesta(success: true, transaccionId: 78));
      await ctrl().aceptarCobro();
      expect(repo.enviados.single.containsKey('cotizacionId'), isFalse);
    });

    test('cotización con conflictos o no convertible bloquea el cobro', () async {
      repo.rev = revision(puede: false); // el POS vuelve a consultar al backend
      await ctrl().cargarCotizacionPos(revision(), si);
      expect(await ctrl().abrirCobro(), isFalse);

      ctrl().cerrarTransaccionOk();
      repo.rev = revision();
      repo.sinCosto = true; // conflicto operativo con el carrito idéntico a la cotización
      await ctrl().cargarCotizacionPos(revision(), si);
      expect(st().cotizacionConflictos, isNotEmpty);
      expect(ctrl().cotizacionCoincide, isTrue);
      expect(await ctrl().abrirCobro(), isFalse);
    });

    test('COTIZACION_NO_VIGENTE: descarta la solicitud, bloquea y refresca la cotización', () async {
      await ctrl().cargarCotizacionPos(revision(), si);
      await ctrl().abrirCobro();
      ctrl().setImporteFormaPago(st().formasPago.first, 230);
      repo.rev = revision(puede: false);
      repo.guardar.add(ApiException('No vigente', statusCode: 409, codigos: ['COTIZACION_NO_VIGENTE']));
      await ctrl().aceptarCobro();
      await Future<void>.delayed(Duration.zero);

      expect(st().ventaPendiente, isNull);
      expect(st().cotizacionPos?.puedeConvertirse, isFalse);
      expect(repo.recuperaciones, greaterThanOrEqualTo(2)); // carga + refresco
    });

    test('COTIZACION_VENTA_DIFERENTE deja un conflicto sin alterar el documento', () async {
      await ctrl().cargarCotizacionPos(revision(), si);
      await ctrl().abrirCobro();
      ctrl().setImporteFormaPago(st().formasPago.first, 230);
      repo.guardar.add(ApiException('Diferente', statusCode: 400, codigos: ['COTIZACION_VENTA_DIFERENTE']));
      await ctrl().aceptarCobro();
      expect(st().cotizacionConflictos.single, contains('no coincide con la cotización'));
      expect(st().cotizacionPos?.puedeConvertirse, isFalse);
    });

    test('Limpiar descarta la cotización cargada', () async {
      await ctrl().cargarCotizacionPos(revision(), si);
      await ctrl().limpiar(si);
      expect(st().cotizacionPos, isNull);
      expect(st().lineas, isEmpty);
    });

    test('guardar cotización exige carrito de venta normal y arma el borrador', () async {
      expect((await ctrl().prepararCotizaciones(crear: true)).abrir, isFalse); // carrito vacío
      await ctrl().agregarPorCodigo('A1', si);
      final r = await ctrl().prepararCotizaciones(crear: true);
      expect(r.abrir, isTrue);
      expect(r.borrador!.detalles.single.articuloId, 1);
      expect((await ctrl().prepararCotizaciones(crear: false)).borrador, isNull);
    });
  });
}
