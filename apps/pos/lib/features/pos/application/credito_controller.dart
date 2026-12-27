import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/providers.dart';
import 'package:cloudrs_core/utils/money.dart';
import 'package:cloudrs_core/auth/auth_controller.dart';
import '../data/credito_models.dart';
import '../data/pending_sale_store.dart';
import '../data/pos_models.dart';
import '../data/pos_repository.dart';
import '../domain/permisos_pos.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import 'pos_controller.dart';
import 'solicitud_engine.dart';

final cobroStoreProvider = Provider<PendingSaleStore>(
    (ref) => PendingSaleStore(ref.watch(configStoreProvider).directorios, nombre: 'cobro-solicitud'));

final devolucionStoreProvider = Provider<PendingSaleStore>(
    (ref) => PendingSaleStore(ref.watch(configStoreProvider).directorios, nombre: 'devolucion-solicitud'));

const _sin = Object();

/// ¿El monto tiene a lo sumo dos decimales?
bool dosDecimales(double v) => ((v * 100) - (v * 100).roundToDouble()).abs() <= 0.000001;

// ===========================================================================
// Cobro de crédito (abonos)
// ===========================================================================

class SeleccionCobro {
  SeleccionCobro({required this.cuentaId, required this.transaccionId, required this.saldoEsperado, required this.texto, required this.monto});
  final int cuentaId;
  int transaccionId;
  double saldoEsperado;
  String texto;
  double monto;
}

class MedioCobroUi {
  MedioCobroUi({required this.id, required this.descripcion, required this.permiteCambio, this.monto = 0});
  final int id;
  final String descripcion;
  final bool permiteCambio;
  double monto;
}

enum PasoCobro { facturas, cobrar }

class CobroCreditoState {
  const CobroCreditoState({
    this.abierto = false,
    this.paso = PasoCobro.facturas,
    this.cliente,
    this.info,
    this.infoCargando = false,
    this.pendientes = const [],
    this.pendCargando = false,
    this.pendError = '',
    this.pagina = 1,
    this.totalPaginas = 1,
    this.seleccion = const {},
    this.previsualizando = false,
    this.ctxTotal = 0,
    this.ctxBalanceAnterior = 0,
    this.ctxBalancePosterior = 0,
    this.aplicaciones = const [],
    this.medios = const [],
    this.mediosCargando = false,
    this.mediosError = '',
    this.solicitud = const SolicitudEstado(),
  });

  final bool abierto;
  final PasoCobro paso;
  final Cliente? cliente;
  final CreditoCliente? info;
  final bool infoCargando;
  final List<CuentaPorCobrar> pendientes;
  final bool pendCargando;
  final String pendError;
  final int pagina, totalPaginas;
  final Map<int, SeleccionCobro> seleccion;
  final bool previsualizando;
  final double ctxTotal, ctxBalanceAnterior, ctxBalancePosterior;
  final List<Map<String, dynamic>> aplicaciones;
  final List<MedioCobroUi> medios;
  final bool mediosCargando;
  final String mediosError;
  final SolicitudEstado solicitud;

  int get seleccionados => seleccion.values.where((s) => s.monto > 0).length;
  double get totalSeleccionado => round2(seleccion.values.where((s) => s.monto > 0).fold(0.0, (a, s) => a + s.monto));
  double get totalRecibido => round2(medios.fold(0.0, (a, m) => a + m.monto));
  double get excedente => (round2(totalRecibido - ctxTotal)).clamp(0, double.infinity).toDouble();

  CobroCreditoState copyWith({
    bool? abierto,
    PasoCobro? paso,
    Object? cliente = _sin,
    Object? info = _sin,
    bool? infoCargando,
    List<CuentaPorCobrar>? pendientes,
    bool? pendCargando,
    String? pendError,
    int? pagina,
    int? totalPaginas,
    Map<int, SeleccionCobro>? seleccion,
    bool? previsualizando,
    double? ctxTotal,
    double? ctxBalanceAnterior,
    double? ctxBalancePosterior,
    List<Map<String, dynamic>>? aplicaciones,
    List<MedioCobroUi>? medios,
    bool? mediosCargando,
    String? mediosError,
    SolicitudEstado? solicitud,
  }) =>
      CobroCreditoState(
        abierto: abierto ?? this.abierto,
        paso: paso ?? this.paso,
        cliente: identical(cliente, _sin) ? this.cliente : cliente as Cliente?,
        info: identical(info, _sin) ? this.info : info as CreditoCliente?,
        infoCargando: infoCargando ?? this.infoCargando,
        pendientes: pendientes ?? this.pendientes,
        pendCargando: pendCargando ?? this.pendCargando,
        pendError: pendError ?? this.pendError,
        pagina: pagina ?? this.pagina,
        totalPaginas: totalPaginas ?? this.totalPaginas,
        seleccion: seleccion ?? this.seleccion,
        previsualizando: previsualizando ?? this.previsualizando,
        ctxTotal: ctxTotal ?? this.ctxTotal,
        ctxBalanceAnterior: ctxBalanceAnterior ?? this.ctxBalanceAnterior,
        ctxBalancePosterior: ctxBalancePosterior ?? this.ctxBalancePosterior,
        aplicaciones: aplicaciones ?? this.aplicaciones,
        medios: medios ?? this.medios,
        mediosCargando: mediosCargando ?? this.mediosCargando,
        mediosError: mediosError ?? this.mediosError,
        solicitud: solicitud ?? this.solicitud,
      );
}

class CobroCreditoController extends Notifier<CobroCreditoState> {
  PosRepository get _repo => ref.read(posRepositoryProvider);
  AvisoNotifier get _aviso => ref.read(avisoProvider.notifier);
  bool _tiene(String c) => ref.read(authControllerProvider).tiene(c);
  int get _usuarioId => ref.read(authControllerProvider).usuario?.id ?? 0;
  int _seqInfo = 0, _seqPend = 0;
  late final SolicitudEngine<CobroCredito> _engine;

  @override
  CobroCreditoState build() {
    _engine = SolicitudEngine<CobroCredito>(
      store: ref.read(cobroStoreProvider),
      usuarioId: () => _usuarioId,
      enviar: (b) => _repo.confirmarCobro(b),
      consultarPorSolicitud: (id) => _repo.cobroPorSolicitud(id),
      confirmada: (d) => d.id > 0,
      alConfirmar: _alConfirmar,
      alRechazar: _alRechazar,
      alCambiar: (e) => state = state.copyWith(solicitud: e),
      codigoReutilizada: 'COBRO_SOLICITUD_REUTILIZADA',
      nombre: 'un cobro de crédito',
      esta: 'este cobro',
    );
    ref.onDispose(_engine.dispose);
    return const CobroCreditoState();
  }

  Future<void> restaurar() => _engine.restaurar();
  Future<void> consultarPendiente() => _engine.consultar();
  Future<void> reintentarPendiente() => _engine.reintentar();

  int get _loteId => ref.read(posControllerProvider).loteId;

  /// `openCobroCreditoSeleccion` (validaciones). true si se puede continuar.
  Future<bool> puedeAbrir() async {
    if (ref.read(posControllerProvider).guardandoVenta) return false;
    if (!_tiene(PermisosPos.creditoConsultar) || !_tiene(PermisosPos.creditoCobrar)) {
      _aviso.error('No tienes permiso para cobrar créditos (credito.consultar y credito.cobrar).');
      return false;
    }
    if (_loteId == 0) {
      final m = ref.read(posControllerProvider).loteMensaje;
      _aviso.error(m.isEmpty ? 'No existe lote abierto, ábralo para cobrar créditos.' : m);
      return false;
    }
    await _engine.restaurar();
    if (_engine.estado.pendiente != null) {
      _aviso.advertencia('Existe un cobro de crédito con resultado pendiente. Consulte o reintente esa misma operación.');
      return false;
    }
    return true;
  }

  /// Selecciona (o cambia) el cliente y carga su balance y facturas.
  void seleccionarCliente(Cliente c) {
    _seqInfo++;
    _seqPend++;
    state = CobroCreditoState(abierto: true, cliente: c, solicitud: state.solicitud);
    unawaited(_cargarInfo());
    unawaited(cargarPendientes(1));
  }

  void cerrar() {
    _seqInfo++;
    _seqPend++;
    state = CobroCreditoState(solicitud: state.solicitud);
  }

  Future<void> _cargarInfo() async {
    final id = state.cliente?.id ?? 0;
    if (id == 0) return;
    final seq = ++_seqInfo;
    state = state.copyWith(infoCargando: true);
    try {
      final r = await _repo.creditoCliente(id);
      if (seq != _seqInfo) return;
      state = state.copyWith(infoCargando: false, info: r.success ? r.data : null);
    } on ApiException {
      if (seq != _seqInfo) return;
      state = state.copyWith(infoCargando: false, info: null);
    }
  }

  Future<void> cargarPendientes(int pagina) async {
    final id = state.cliente?.id ?? 0;
    if (id == 0) return;
    final seq = ++_seqPend;
    state = state.copyWith(pendCargando: true, pendError: '', pagina: pagina);
    try {
      final r = await _repo.pendientesCredito(id, pagina, 20);
      if (seq != _seqPend) return;
      if (!r.success || r.data == null) {
        state = state.copyWith(
            pendCargando: false,
            pendError: r.message ?? 'No fue posible obtener las facturas pendientes.',
            pendientes: const [],
            totalPaginas: 1);
        return;
      }
      final d = r.data!;
      // Actualiza el saldo leído de las filas ya seleccionadas sin tocar el monto capturado.
      for (final it in d.items) {
        final sel = state.seleccion[it.id];
        if (sel != null) {
          sel.saldoEsperado = it.saldoPendiente;
          sel.transaccionId = it.transaccionId;
        }
      }
      state = state.copyWith(
          pendCargando: false, pendientes: d.items, totalPaginas: d.totalPages, pagina: d.currentPage);
    } on ApiException catch (e) {
      if (seq != _seqPend) return;
      state = state.copyWith(pendCargando: false, pendError: e.message, pendientes: const [], totalPaginas: 1);
    }
  }

  // ---- selección
  Map<int, SeleccionCobro> _copiaSel() => Map.of(state.seleccion);

  void alternarFactura(CuentaPorCobrar it, bool marcado) {
    final m = _copiaSel();
    if (!marcado) {
      m.remove(it.id);
    } else {
      final saldo = round2(it.saldoPendiente);
      m[it.id] = SeleccionCobro(
          cuentaId: it.id, transaccionId: it.transaccionId, saldoEsperado: saldo, texto: saldo.toStringAsFixed(2), monto: saldo);
    }
    state = state.copyWith(seleccion: m);
  }

  void cambiarMonto(CuentaPorCobrar it, String valor) {
    final raw = valor.replaceAll(',', '').trim();
    final m = _copiaSel();
    if (raw.isEmpty) {
      m.remove(it.id);
    } else {
      m[it.id] = SeleccionCobro(
        cuentaId: it.id,
        transaccionId: it.transaccionId,
        saldoEsperado: round2(it.saldoPendiente),
        texto: raw,
        monto: double.tryParse(raw) ?? double.nan,
      );
    }
    state = state.copyWith(seleccion: m);
  }

  bool filaCompleta(CuentaPorCobrar it) {
    final s = state.seleccion[it.id];
    return s != null && s.monto > 0 && round2(s.monto) == round2(it.saldoPendiente);
  }

  bool filaInvalida(CuentaPorCobrar it) {
    final s = state.seleccion[it.id];
    if (s == null) return false;
    return !(s.monto > 0) || s.monto > it.saldoPendiente + 0.0049 || !dosDecimales(s.monto);
  }

  /// "Aceptar" de la selección: valida y previsualiza (no escribe nada).
  Future<void> aceptarSeleccion() async {
    final id = state.cliente?.id ?? 0;
    if (id == 0 || state.previsualizando || state.pendCargando) return;
    final m = _copiaSel()..removeWhere((_, s) => !(s.monto > 0));
    final apl = [
      for (final s in m.values)
        {'cuentaPorCobrarId': s.cuentaId, 'monto': round2(s.monto), 'saldoEsperado': round2(s.saldoEsperado)}
    ];
    state = state.copyWith(seleccion: m);
    if (apl.isEmpty) {
      _aviso.error('Seleccione al menos una factura con un importe positivo.');
      return;
    }
    if (apl.length > 100) {
      _aviso.error('Máximo 100 facturas por cobro. Reduzca la selección.');
      return;
    }
    final invalida = apl.any((a) {
      final monto = a['monto'] as double, saldo = a['saldoEsperado'] as double;
      return !(monto > 0) || monto > saldo + 0.0049 || !dosDecimales(monto);
    });
    if (invalida) {
      _aviso.error(
          'Cada abono debe ser mayor que cero, con hasta dos decimales y sin superar el saldo pendiente de la factura.');
      return;
    }
    state = state.copyWith(previsualizando: true);
    try {
      final r = await _repo.previsualizarCobro({'clienteId': id, 'aplicaciones': apl});
      state = state.copyWith(previsualizando: false);
      if (state.cliente?.id != id) return;
      if (!r.success || r.data == null) {
        _aviso.error(r.message ?? 'No fue posible previsualizar el cobro.');
        return;
      }
      final p = r.data!;
      state = state.copyWith(
        paso: PasoCobro.cobrar,
        ctxTotal: round2(p.total),
        ctxBalanceAnterior: p.balanceAnterior,
        ctxBalancePosterior: p.balancePosterior,
        aplicaciones: apl,
      );
      unawaited(cargarMedios());
    } on ApiException catch (e) {
      state = state.copyWith(previsualizando: false);
      _aviso.error(e.message);
    }
  }

  Future<void> cargarMedios() async {
    state = state.copyWith(mediosCargando: true, mediosError: '');
    try {
      final r = await _repo.mediosPagoCobro();
      if (!r.success) {
        state = state.copyWith(
            mediosCargando: false,
            medios: const [],
            mediosError: r.message ?? 'No fue posible obtener los medios de pago del cobro.');
        return;
      }
      final previos = {for (final m in state.medios) m.id: m.monto};
      state = state.copyWith(
        mediosCargando: false,
        medios: [
          for (final m in r.data ?? const <MedioPago>[])
            MedioCobroUi(id: m.id, descripcion: m.descripcion, permiteCambio: m.permiteCambio, monto: previos[m.id] ?? 0)
        ],
      );
    } on ApiException catch (e) {
      state = state.copyWith(mediosCargando: false, medios: const [], mediosError: e.message);
    }
  }

  void cambiarMedio(MedioCobroUi m, double v) {
    m.monto = v;
    state = state.copyWith(medios: List.of(state.medios));
  }

  void volverASeleccion() => state = state.copyWith(paso: PasoCobro.facturas, aplicaciones: const []);

  /// `confirmarCobroCredito`.
  Future<void> confirmar() async {
    if (state.paso != PasoCobro.cobrar || _engine.ocupado) return;
    if (!_tiene(PermisosPos.creditoCobrar) || !_tiene(PermisosPos.creditoConsultar)) {
      _aviso.error('No tienes permiso para registrar cobros de crédito (credito.cobrar).');
      return;
    }
    if (_loteId == 0) {
      _aviso.error('No existe lote abierto, ábralo para cobrar créditos.');
      return;
    }
    await _engine.restaurar();
    if (_engine.estado.pendiente != null) {
      await _engine.consultar();
      return;
    }
    if (state.mediosCargando || state.mediosError.isNotEmpty || state.medios.isEmpty) {
      _aviso.error(state.mediosError.isNotEmpty ? state.mediosError : 'No hay medios de pago disponibles para el cobro.');
      return;
    }
    if (state.medios.any((m) => !m.monto.isFinite || m.monto < 0 || !dosDecimales(m.monto))) {
      _aviso.error('Revise los importes: solo montos positivos con hasta dos decimales.');
      return;
    }
    final pagos = [
      for (final m in state.medios)
        if (m.monto > 0) {'formaPagoId': m.id, 'monto': round2(m.monto)}
    ];
    if (pagos.isEmpty) {
      _aviso.error('Capture al menos un medio de pago con importe positivo.');
      return;
    }
    if (pagos.length > 10) {
      _aviso.error('Máximo 10 medios distintos por cobro.');
      return;
    }
    if (state.totalRecibido + 0.0049 < state.ctxTotal) {
      _aviso.error('El importe recibido no cubre el total del abono seleccionado.');
      return;
    }
    final exc = state.excedente;
    if (exc > 0) {
      final maxCambiable = state.medios.where((m) => m.permiteCambio).fold<double>(0, (a, m) => m.monto > a ? m.monto : a);
      if (exc > maxCambiable + 0.0049) {
        _aviso.error('El cambio debe provenir de un medio que permite cambio y no exceder lo recibido en ese medio.');
        return;
      }
    }
    final ok = await _engine.iniciar({
      'clienteId': state.cliente!.id,
      'loteId': _loteId,
      'aplicaciones': [for (final a in state.aplicaciones) Map<String, dynamic>.of(a)],
      'pagos': pagos,
    });
    if (!ok) _aviso.error('No se pudo conservar el cobro para recuperación. No se envió el abono.');
  }

  Future<void> _alConfirmar(CobroCredito c, VentaPendiente p) async {
    final lote = c.loteId != 0 ? c.loteId : _loteId;
    cerrar();
    ref.read(posControllerProvider.notifier).mostrarResultadoCredito(
          mensaje: 'Abono a crédito registrado.',
          cambio: c.cambio,
          formaPago: c.formaPagoCambio,
          loteId: lote,
        );
  }

  void _alRechazar(RechazoSolicitud r) {
    if (r.codigos.contains('COBRO_SALDO_CAMBIO')) {
      unawaited(_recuperarTrasConflicto(r.mensaje));
      return;
    }
    if (r.codigos.contains('COBRO_MEDIO_NO_ADMITIDO')) unawaited(cargarMedios());
    _aviso.error(r.mensaje);
  }

  /// COBRO_SALDO_CAMBIO: vuelve a las facturas, resincroniza saldos y quita las ya saldadas.
  Future<void> _recuperarTrasConflicto(String mensaje) async {
    _aviso.error(mensaje);
    state = state.copyWith(paso: PasoCobro.facturas, aplicaciones: const []);
    final id = state.cliente?.id ?? 0;
    if (id == 0) return;
    try {
      final r = await _repo.pendientesCredito(id, 1, 500);
      final items = r.success ? (r.data?.items ?? const <CuentaPorCobrar>[]) : const <CuentaPorCobrar>[];
      final porId = {for (final i in items) i.id: i};
      final m = _copiaSel();
      var quitadas = 0;
      for (final e in m.entries.toList()) {
        final it = porId[e.key];
        if (it == null) {
          m.remove(e.key);
          quitadas++;
        } else {
          e.value.saldoEsperado = it.saldoPendiente;
          e.value.transaccionId = it.transaccionId;
        }
      }
      state = state.copyWith(seleccion: m);
      if (quitadas > 0) {
        _aviso.advertencia(
            '$quitadas factura(s) ya no tienen saldo pendiente y se quitaron de la selección. Revise los importes.');
      }
    } on ApiException {
      // se recarga la página igualmente
    }
    unawaited(cargarPendientes(state.pagina));
    unawaited(_cargarInfo());
  }
}

final cobroCreditoProvider =
    NotifierProvider<CobroCreditoController, CobroCreditoState>(CobroCreditoController.new);

// ===========================================================================
// Devolución de venta a crédito
// ===========================================================================

class SeleccionDev {
  SeleccionDev({this.cantidad, Set<int>? series}) : series = series ?? <int>{};
  double? cantidad;
  Set<int> series;
}

enum PasoDev { consulta, seleccion, confirmar }

class DevolucionCreditoState {
  const DevolucionCreditoState({
    this.abierto = false,
    this.paso = PasoDev.consulta,
    this.cargando = false,
    this.error = '',
    this.disponible,
    this.seleccion = const {},
    this.envio = false,
    this.previsualizando = false,
    this.preview,
    this.body,
    this.medios = const [],
    this.mediosCargando = false,
    this.mediosError = '',
    this.medioId,
    this.solicitud = const SolicitudEstado(),
  });

  final bool abierto;
  final PasoDev paso;
  final bool cargando;
  final String error;
  final DevolucionVentaDisponible? disponible;
  final Map<int, SeleccionDev> seleccion;
  final bool envio, previsualizando;
  final DevolucionPrevisualizacion? preview;

  /// Cuerpo de la previsualización: se reutiliza tal cual al confirmar.
  final Map<String, dynamic>? body;
  final List<MedioPago> medios;
  final bool mediosCargando;
  final String mediosError;
  final int? medioId;
  final SolicitudEstado solicitud;

  DevolucionCreditoState copyWith({
    bool? abierto,
    PasoDev? paso,
    bool? cargando,
    String? error,
    Object? disponible = _sin,
    Map<int, SeleccionDev>? seleccion,
    bool? envio,
    bool? previsualizando,
    Object? preview = _sin,
    Object? body = _sin,
    List<MedioPago>? medios,
    bool? mediosCargando,
    String? mediosError,
    Object? medioId = _sin,
    SolicitudEstado? solicitud,
  }) =>
      DevolucionCreditoState(
        abierto: abierto ?? this.abierto,
        paso: paso ?? this.paso,
        cargando: cargando ?? this.cargando,
        error: error ?? this.error,
        disponible: identical(disponible, _sin) ? this.disponible : disponible as DevolucionVentaDisponible?,
        seleccion: seleccion ?? this.seleccion,
        envio: envio ?? this.envio,
        previsualizando: previsualizando ?? this.previsualizando,
        preview: identical(preview, _sin) ? this.preview : preview as DevolucionPrevisualizacion?,
        body: identical(body, _sin) ? this.body : body as Map<String, dynamic>?,
        medios: medios ?? this.medios,
        mediosCargando: mediosCargando ?? this.mediosCargando,
        mediosError: mediosError ?? this.mediosError,
        medioId: identical(medioId, _sin) ? this.medioId : medioId as int?,
        solicitud: solicitud ?? this.solicitud,
      );
}

class DevolucionCreditoController extends Notifier<DevolucionCreditoState> {
  PosRepository get _repo => ref.read(posRepositoryProvider);
  AvisoNotifier get _aviso => ref.read(avisoProvider.notifier);
  bool _tiene(String c) => ref.read(authControllerProvider).tiene(c);
  int get _usuarioId => ref.read(authControllerProvider).usuario?.id ?? 0;
  int _seq = 0;
  late final SolicitudEngine<DevolucionCredito> _engine;

  static const _codigosDisponibilidad = {
    'DEVOLUCION_CANTIDAD_EXCEDIDA',
    'DEVOLUCION_SERIE_NO_DISPONIBLE',
    'DEVOLUCION_ENVIO_NO_DISPONIBLE',
  };

  @override
  DevolucionCreditoState build() {
    _engine = SolicitudEngine<DevolucionCredito>(
      store: ref.read(devolucionStoreProvider),
      usuarioId: () => _usuarioId,
      enviar: (b) => _repo.confirmarDevolucion(b),
      consultarPorSolicitud: (id) => _repo.devolucionPorSolicitud(id),
      confirmada: (d) => d.id > 0,
      alConfirmar: _alConfirmar,
      alRechazar: _alRechazar,
      alCambiar: (e) => state = state.copyWith(solicitud: e),
      codigoReutilizada: 'DEVOLUCION_SOLICITUD_REUTILIZADA',
      nombre: 'una devolución de venta a crédito',
      esta: 'esta devolución',
    );
    ref.onDispose(_engine.dispose);
    return const DevolucionCreditoState();
  }

  Future<void> restaurar() => _engine.restaurar();
  Future<void> consultarPendiente() => _engine.consultar();
  Future<void> reintentarPendiente() => _engine.reintentar();

  int get _loteId => ref.read(posControllerProvider).loteId;

  Future<bool> puedeAbrir() async {
    if (ref.read(posControllerProvider).guardandoVenta) return false;
    if (!_tiene(PermisosPos.creditoConsultar) || !_tiene(PermisosPos.creditoDevolver)) {
      _aviso.error('No tienes permiso para devolver ventas a crédito (credito.consultar y credito.devolver).');
      return false;
    }
    if (_loteId == 0) {
      final m = ref.read(posControllerProvider).loteMensaje;
      _aviso.error(m.isEmpty ? 'No existe lote abierto, ábralo para devolver ventas a crédito.' : m);
      return false;
    }
    await _engine.restaurar();
    if (_engine.estado.pendiente != null) {
      _aviso.advertencia('Existe una devolución de crédito con resultado pendiente. Consulte o reintente esa misma operación.');
      return false;
    }
    return true;
  }

  void abrir() {
    _seq++;
    state = DevolucionCreditoState(abierto: true, solicitud: state.solicitud);
  }

  void cerrar() {
    _seq++;
    state = DevolucionCreditoState(solicitud: state.solicitud);
  }

  /// "Otra venta": vuelve a la consulta.
  void otraVenta() => abrir();

  Future<void> consultar(int ventaId, {bool irASeleccion = true}) async {
    if (ventaId <= 0 || state.cargando) return;
    final seq = ++_seq;
    state = state.copyWith(
        cargando: true, error: '', disponible: null, seleccion: {}, envio: false, preview: null, body: null);
    try {
      final r = await _repo.devolucionDisponible(ventaId);
      if (seq != _seq) return;
      final d = r.data;
      if (!r.success || d == null) {
        state = state.copyWith(cargando: false, error: r.message ?? 'No fue posible consultar la venta para devolución.');
        return;
      }
      if (!d.valido) {
        state = state.copyWith(
            cargando: false,
            error: r.message ?? 'La venta no tiene una copia fiscal válida para devolución; requiere revisión administrativa.');
        return;
      }
      state = state.copyWith(cargando: false, disponible: d, paso: irASeleccion ? PasoDev.seleccion : state.paso);
    } on ApiException catch (e) {
      if (seq != _seq) return;
      state = state.copyWith(cargando: false, error: e.message);
    }
  }

  // ---- selección
  Map<int, SeleccionDev> _copia() => {
        for (final e in state.seleccion.entries) e.key: SeleccionDev(cantidad: e.value.cantidad, series: {...e.value.series})
      };

  bool lineaSeleccionada(DevolucionLineaDisponible l) {
    final e = state.seleccion[l.transaccionDetalleId];
    if (e == null) return false;
    return l.requiereSerie ? e.series.isNotEmpty : (e.cantidad ?? 0) > 0;
  }

  bool lineaInvalida(DevolucionLineaDisponible l) {
    final e = state.seleccion[l.transaccionDetalleId];
    if (e == null || l.requiereSerie) return false;
    final c = e.cantidad ?? double.nan;
    return !(c > 0) || c > l.cantidadDisponible + 0.0049 || !dosDecimales(c);
  }

  void alternarLinea(DevolucionLineaDisponible l, bool marcado) {
    final m = _copia();
    if (!marcado) {
      m.remove(l.transaccionDetalleId);
    } else if (l.requiereSerie) {
      final ids = l.series.where((s) => s.disponible).map((s) => s.id).toSet();
      if (ids.isEmpty) {
        m.remove(l.transaccionDetalleId);
      } else {
        m[l.transaccionDetalleId] = SeleccionDev(cantidad: ids.length.toDouble(), series: ids);
      }
    } else {
      m[l.transaccionDetalleId] = SeleccionDev(cantidad: round2(l.cantidadDisponible));
    }
    state = state.copyWith(seleccion: m);
  }

  void cambiarCantidad(DevolucionLineaDisponible l, String valor) {
    final raw = valor.replaceAll(',', '').trim();
    final m = _copia();
    if (raw.isEmpty) {
      m.remove(l.transaccionDetalleId);
    } else {
      (m[l.transaccionDetalleId] ??= SeleccionDev()).cantidad = double.tryParse(raw) ?? double.nan;
    }
    state = state.copyWith(seleccion: m);
  }

  void alternarSerie(DevolucionLineaDisponible l, int serieId, bool marcado) {
    final m = _copia();
    final e = (m[l.transaccionDetalleId] ??= SeleccionDev());
    marcado ? e.series.add(serieId) : e.series.remove(serieId);
    e.cantidad = e.series.length.toDouble();
    if (e.series.isEmpty) m.remove(l.transaccionDetalleId);
    state = state.copyWith(seleccion: m);
  }

  void alternarEnvio(bool v) => state = state.copyWith(envio: v);

  int get lineasSeleccionadas =>
      (state.disponible?.lineas ?? const <DevolucionLineaDisponible>[]).where(lineaSeleccionada).length;

  bool get puedePrevisualizar {
    final d = state.disponible;
    if (d == null || state.cargando) return false;
    if (d.lineas.any(lineaInvalida)) return false;
    return lineasSeleccionadas > 0 || (state.envio && d.envioDisponible > 0);
  }

  List<Map<String, dynamic>> _lineasRequest() {
    final r = <Map<String, dynamic>>[];
    for (final l in state.disponible?.lineas ?? const <DevolucionLineaDisponible>[]) {
      final e = state.seleccion[l.transaccionDetalleId];
      if (e == null) continue;
      final cant = l.requiereSerie ? e.series.length.toDouble() : round2(e.cantidad ?? 0);
      if (!(cant > 0)) continue;
      r.add({'transaccionDetalleId': l.transaccionDetalleId, 'cantidad': cant, 'articuloSerieIds': e.series.toList()});
    }
    return r;
  }

  Future<void> aceptarSeleccion() async {
    final d = state.disponible;
    if (d == null || state.previsualizando || state.cargando) return;
    final lineas = _lineasRequest();
    final series = lineas.fold<int>(0, (a, l) => a + (l['articuloSerieIds'] as List).length);
    String? err;
    if (lineas.length > 100) {
      err = 'Máximo 100 líneas por devolución. Reduzca la selección.';
    } else if (series > 1000) {
      err = 'Máximo 1000 series por devolución. Reduzca la selección.';
    } else if (lineas.isEmpty && !state.envio) {
      err = 'Seleccione al menos una línea o el envío para devolver.';
    } else if (lineas.any((l) => !((l['cantidad'] as double) > 0) || !dosDecimales(l['cantidad'] as double))) {
      err = 'Cada cantidad debe ser mayor que cero, con hasta dos decimales y sin superar el disponible de la línea.';
    } else if (d.lineas.any(lineaInvalida)) {
      err = 'Hay cantidades fuera del rango disponible; corrija antes de continuar.';
    }
    if (err != null) {
      state = state.copyWith(error: err);
      return;
    }
    final body = <String, dynamic>{
      'transaccionId': d.transaccionId,
      'loteId': _loteId,
      'saldoEsperado': round2(d.saldoPendiente),
      'devolverEnvio': d.envioDisponible > 0 && state.envio,
      'lineas': lineas,
    };
    state = state.copyWith(error: '', previsualizando: true);
    try {
      final r = await _repo.previsualizarDevolucion(body);
      state = state.copyWith(previsualizando: false);
      if (state.disponible?.transaccionId != d.transaccionId) return;
      final p = r.data;
      if (!r.success || p == null) {
        if (r.codigos.contains('DEVOLUCION_SALDO_CAMBIO') || r.codigos.any(_codigosDisponibilidad.contains)) {
          _recuperarTrasConflicto(r.message ?? 'La disponibilidad de la venta cambió. Revise la selección nuevamente.');
          return;
        }
        state = state.copyWith(error: r.message ?? 'No fue posible previsualizar la devolución.');
        return;
      }
      state = state.copyWith(paso: PasoDev.confirmar, preview: p, body: body, medioId: null, error: '');
      if (p.reintegro > 0) {
        unawaited(cargarMedios());
      } else {
        state = state.copyWith(medios: const [], mediosError: '');
      }
    } on ApiException catch (e) {
      state = state.copyWith(previsualizando: false);
      _errorDisponibilidad(e);
    }
  }

  Future<void> cargarMedios() async {
    state = state.copyWith(mediosCargando: true, mediosError: '');
    try {
      final r = await _repo.mediosReintegro();
      if (!r.success) {
        state = state.copyWith(
            mediosCargando: false, medios: const [], mediosError: r.message ?? 'No fue posible obtener los medios de reintegro.');
        return;
      }
      final lista = r.data ?? const <MedioPago>[];
      state = state.copyWith(
          mediosCargando: false,
          medios: lista,
          mediosError: lista.isEmpty ? 'No hay medios de reintegro disponibles.' : '');
    } on ApiException catch (e) {
      state = state.copyWith(mediosCargando: false, medios: const [], mediosError: e.message);
    }
  }

  void elegirMedio(int? id) => state = state.copyWith(medioId: id);

  void volverASeleccion() => state = state.copyWith(paso: PasoDev.seleccion, preview: null, body: null, error: '');

  static bool motivoValido(String m) {
    final n = m.trim().length;
    return n >= 3 && n <= 500;
  }

  Future<void> confirmar(String motivoRaw) async {
    final p = state.preview, body = state.body;
    if (p == null || body == null || state.paso != PasoDev.confirmar) return;
    if (_engine.ocupado || _engine.estado.pendiente != null || _engine.estado.bloqueada) return;
    final motivo = motivoRaw.trim();
    if (!motivoValido(motivo)) {
      state = state.copyWith(error: 'Ingresa un motivo de 3 a 500 caracteres.');
      return;
    }
    int? medio;
    if (round2(p.reintegro) > 0) {
      medio = state.medioId;
      if (medio == null) {
        state = state.copyWith(error: 'Seleccione el medio con el que se registrará el reintegro al cliente.');
        return;
      }
    }
    if (_usuarioId == 0) {
      state = state.copyWith(error: 'La sesión expiró. Inicia sesión nuevamente.');
      return;
    }
    final ok = await _engine.iniciar({...body, 'motivo': motivo, 'formaPagoReintegroId': medio});
    if (!ok) state = state.copyWith(error: 'No se pudo conservar la devolución para recuperación. No se envió la devolución.');
  }

  Future<void> _alConfirmar(DevolucionCredito d, VentaPendiente p) async {
    final lote = d.loteId != 0 ? d.loteId : _loteId;
    cerrar();
    ref.read(posControllerProvider.notifier).mostrarResultadoCredito(
          mensaje: 'Devolución de venta a crédito registrada.',
          cambio: d.reintegro,
          formaPago: d.medioReintegro,
          loteId: lote,
        );
  }

  void _alRechazar(RechazoSolicitud r) {
    if (r.codigos.contains('DEVOLUCION_SALDO_CAMBIO')) {
      _recuperarTrasConflicto(r.mensaje);
      return;
    }
    if (r.codigos.any(_codigosDisponibilidad.contains)) _recargarDisponible();
    state = state.copyWith(error: r.mensaje);
  }

  void _errorDisponibilidad(ApiException e) {
    if (e.codigos.contains('DEVOLUCION_SALDO_CAMBIO') || e.codigos.any(_codigosDisponibilidad.contains)) {
      _recuperarTrasConflicto(e.message);
      return;
    }
    state = state.copyWith(error: e.message);
  }

  /// Recarga el documento y regresa a la selección: un reintegro nuevo exige revisión.
  void _recargarDisponible() {
    final id = state.disponible?.transaccionId ?? (state.body?['transaccionId'] as int?) ?? 0;
    state = state.copyWith(paso: PasoDev.seleccion, preview: null, body: null);
    if (id > 0) unawaited(consultar(id));
  }

  void _recuperarTrasConflicto(String mensaje) {
    _aviso.error(mensaje);
    _recargarDisponible();
  }
}

final devolucionCreditoProvider =
    NotifierProvider<DevolucionCreditoController, DevolucionCreditoState>(DevolucionCreditoController.new);
