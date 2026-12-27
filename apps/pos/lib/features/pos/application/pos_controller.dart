import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/providers.dart';
import 'package:cloudrs_core/utils/money.dart';
import 'package:cloudrs_core/auth/auth_controller.dart';
import '../data/cotizacion_models.dart';
import '../data/pending_sale_store.dart';
import '../data/pos_models.dart';
import '../data/pos_repository.dart';
import '../data/ticket_printer.dart';
import '../domain/cart_line.dart';
import '../domain/cotizacion_pos.dart';
import '../domain/espera_snapshot.dart';
import '../domain/permisos_pos.dart';
import '../domain/pos_calculator.dart';
import '../domain/series_validator.dart';
import '../domain/venta_builder.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import 'pos_state.dart';

final posRepositoryProvider =
    Provider<PosRepository>((ref) => PosRepository(ref.watch(dioProvider)));

final pendingSaleStoreProvider =
    Provider<PendingSaleStore>((ref) => PendingSaleStore(ref.watch(configStoreProvider).directorios));

final esperaPendienteStoreProvider =
    Provider<EsperaPendienteStore>((ref) => EsperaPendienteStore(ref.watch(configStoreProvider).directorios));

final ticketPrinterProvider = Provider<TicketPrinter>((_) => TicketPrinterWindows());

/// Resultado de agregar un artículo al carrito.
enum ResultadoAgregar { agregado, rechazado }

typedef _Trabajo = ({String etiqueta, String nombre});

class PosController extends Notifier<PosState> {
  PosRepository get _repo => ref.read(posRepositoryProvider);
  PendingSaleStore get _store => ref.read(pendingSaleStoreProvider);
  AvisoNotifier get _aviso => ref.read(avisoProvider.notifier);

  /// Diálogo de confirmación de la UI (lo asigna la pantalla). Usado por la impresión "Preguntar".
  Confirmar? confirmarUi;

  Timer? _timerReintento;
  int _reintentos = 0;
  ConfiguracionPos? _configuracion;
  ConfiguracionPos? get configuracion => _configuracion;

  @override
  PosState build() {
    ref.onDispose(() => _timerReintento?.cancel());
    return const PosState();
  }

  int get _usuarioId => ref.read(authControllerProvider).usuario?.id ?? 0;
  String get _login => ref.read(authControllerProvider).usuario?.login ?? '';

  // --------------------------------------------------------------- arranque

  /// Secuencia de `ngOnInit`: terminal → lote abierto → configuración e impuestos.
  Future<void> iniciar(int terminalNumero) async {
    state = const PosState();
    await restaurarPendiente();
    try {
      final t = await _repo.terminalPorNumero(terminalNumero);
      if (!t.success || t.data == null) {
        _bloquear(t.message ?? 'La terminal no existe en la base de datos');
        return;
      }
      state = state.copyWith(terminal: t.data);
      await _cargarLote(t.data!.id);
      await Future.wait([_cargarConfiguracion(), _cargarImpuestos()]);
    } on ApiException catch (e) {
      _bloquear(e.message);
    }
  }

  void _bloquear(String mensaje) {
    state = state.copyWith(arranque: PosArranque.bloqueado, mensajeBloqueo: mensaje);
    _aviso.error(mensaje);
  }

  Future<void> _cargarLote(int terminalId) async {
    var loteId = 0;
    var mensaje = '';
    try {
      final r = await _repo.loteAbierto(terminalId);
      if (!r.success) {
        mensaje = r.message ?? 'No existe lote, creelo para continuar';
      } else {
        loteId = r.data ?? 0;
        if (loteId == 0) mensaje = r.message ?? 'No existe lote, creelo para continuar';
      }
    } on ApiException {
      mensaje = 'No fue posible obtener el lote abierto.';
    }
    if (mensaje.isNotEmpty) _aviso.error(mensaje);
    // Como en la web, la pantalla se habilita aunque no haya lote (solo se bloquea el cobro).
    state = state.copyWith(arranque: PosArranque.listo, loteId: loteId, loteMensaje: mensaje);
  }

  Future<void> recargarLote() async {
    final id = state.terminal?.id;
    if (id != null) await _cargarLote(id);
  }

  Future<void> _cargarConfiguracion() async {
    try {
      final r = await _repo.configuracion();
      final c = r.data;
      _configuracion = c;
      state = state.copyWith(
        tienda: c?.tienda ?? '',
        impuestoIncluidoEnPrecio: c?.impuestoIncluidoEnPrecio ?? false,
      );
    } on ApiException {
      state = state.copyWith(tienda: '', impuestoIncluidoEnPrecio: false);
    }
  }

  Future<void> _cargarImpuestos() async {
    try {
      final r = await _repo.impuestos();
      state = state.copyWith(
        impuestos: r.success ? {for (final i in r.data ?? const <ImpuestoPos>[]) i.id: i} : {},
      );
    } on ApiException {
      state = state.copyWith(impuestos: {});
    }
  }

  // ---------------------------------------------------------------- carrito

  double _porcentaje(int impuestoId) =>
      impuestoId == 0 ? 0 : (state.impuestos[impuestoId]?.porcentaje ?? 0);

  void _recalcular(CartLine l) => PosCalculator.recalcularLinea(
        l,
        impuestoPorcentaje: _porcentaje(l.impuestoId),
        impuestoIncluidoEnPrecio: state.impuestoIncluidoEnPrecio,
        modoDevolucion: state.modoDevolucion,
      );

  /// Reemplaza la lista para notificar cambios (las líneas se mutan en sitio).
  void _emitirLineas([List<CartLine>? nuevas]) =>
      state = state.copyWith(lineas: List.of(nuevas ?? state.lineas));

  /// `onScanCodigoArticulo`. Devuelve true si el artículo se agregó (limpiar el input).
  Future<bool> agregarPorCodigo(String codigoRaw, Confirmar confirmar) async {
    final codigo = codigoRaw.trim();
    if (codigo.isEmpty || state.cotizacionCargando) return false;
    try {
      final r = await _repo.articuloPorCodigo(codigo);
      if (!r.success || r.data == null) {
        _aviso.error(r.message ?? 'No fue posible obtener el artículo.');
        return false;
      }
      return await _agregarArticulo(r.data!, confirmar) == ResultadoAgregar.agregado;
    } on ApiException catch (e) {
      _aviso.error(e.message);
      return false;
    }
  }

  /// `addArticuloToDetalle`.
  Future<ResultadoAgregar> _agregarArticulo(ArticuloPos a, Confirmar confirmar) async {
    final disponible = a.disponible;
    if (!state.modoDevolucion && disponible < 1) {
      final ok = await confirmar(
        titulo: 'Sin inventario',
        mensaje:
            'El artículo ${a.codigo} · ${a.descripcion} no tiene inventario disponible (disponible: ${_num(disponible)}). ¿Desea agregarlo a la venta de todos modos?',
        confirmar: 'Aceptar',
        cancelar: 'Rechazar',
        advertencia: true,
      );
      if (!ok) return ResultadoAgregar.rechazado;
    }

    final precioCompleto = a.precio;
    final precioOferta = a.precioOferta ?? 0;
    final enOferta = a.enOferta && precioOferta > 0;
    final precio = enOferta ? precioOferta : precioCompleto;

    if (a.requiereSerie) {
      if (state.modoDevolucion || state.lineas.any((d) => d.cantidad < 0)) {
        _aviso.error('No se pueden mezclar devoluciones con ventas serializadas.');
        return ResultadoAgregar.rechazado;
      }
      if (ref.read(authControllerProvider).usuario == null) {
        _aviso.error('La venta de artículos serializados requiere sesión autenticada.');
        return ResultadoAgregar.rechazado;
      }
    }

    final existente = state.lineas.where((d) => d.articuloId == a.id).firstOrNull;
    if (existente != null) {
      final nuevaAbs = existente.cantidad.abs() + 1;
      existente.cantidad = state.modoDevolucion ? -nuevaAbs : nuevaAbs;
      _recalcular(existente);
      _emitirLineas();
      if (existente.requiereSerie) abrirSeries(existente);
      return ResultadoAgregar.agregado;
    }

    final linea = CartLine(
      articuloId: a.id,
      codigo: a.codigo,
      descripcion: a.descripcion,
      precio: precio,
      precioCompleto: precioCompleto,
      enOferta: enOferta,
      costo: a.costo ?? 0,
      impuestoId: a.impuestoId ?? 0,
      existencia: disponible,
      requiereSerie: a.requiereSerie,
      precioLimiteInferior: a.precioLimiteInferior,
      precioA: a.precioA,
      precioB: a.precioB,
      precioC: a.precioC,
      precioOferta: a.precioOferta,
      cantidad: state.modoDevolucion ? -1 : 1,
    );
    _recalcular(linea);
    _emitirLineas([...state.lineas, linea]);
    if (linea.requiereSerie) abrirSeries(linea);
    final titulo = (a.mensajeTitulo ?? '').trim();
    final mensaje = (a.mensaje ?? '').trim();
    if (titulo.isNotEmpty || mensaje.isNotEmpty) {
      state = state.copyWith(mensajeArticulo: MensajeArticulo(titulo, mensaje));
    }
    return ResultadoAgregar.agregado;
  }

  /// `setCantidad`. [confirmar] se usa para la advertencia de inventario al aumentar.
  Future<void> setCantidad(CartLine d, double cantidad, Confirmar confirmar) async {
    final esDevolucion = d.cantidad < 0;
    final prevAbs = d.cantidad.abs();
    final valor = cantidad.isNaN || cantidad == 0 ? 1.0 : cantidad.abs();
    final abs = d.requiereSerie
        ? (valor.floorToDouble() < 1 ? 1.0 : valor.floorToDouble())
        : (round2(valor) < 0.01 ? 0.01 : round2(valor));

    if (!state.modoDevolucion && !esDevolucion && abs > prevAbs && abs > (d.existenciaActual ?? d.existencia)) {
      final ok = await confirmar(
        titulo: 'Sin inventario',
        mensaje:
            'El artículo ${d.codigo} · ${d.descripcion} no tiene inventario disponible para la cantidad ${_num(abs)} (disponible: ${_num(d.existenciaActual ?? d.existencia)}). ¿Desea agregarlo de todos modos?',
        confirmar: 'Aceptar',
        cancelar: 'Rechazar',
        advertencia: true,
      );
      if (!ok) return;
    }
    d.cantidad = esDevolucion ? -abs : abs;
    _recalcular(d);
    _emitirLineas();
    if (d.requiereSerie && !esDevolucion) abrirSeries(d);
  }

  Future<void> incrementar(CartLine d, Confirmar c) => setCantidad(d, d.cantidad.abs() + 1, c);

  Future<void> decrementar(CartLine d, Confirmar c) => setCantidad(d, d.cantidad.abs() - 1, c);

  /// `commitPrecio`. Devuelve el texto que debe quedar en el input.
  String confirmarPrecio(CartLine d, String texto) {
    final nuevo = parseMonto(texto).abs();
    final limite = (d.precioLimiteInferior ?? 0).abs();
    if (limite > 0 && nuevo < limite) {
      _aviso.advertencia('El precio ingresado es menor al limite permitido');
      return formatoMiles(d.precio);
    }
    final signo = (d.cantidad < 0 || state.modoDevolucion) ? -1 : 1;
    d.precio = signo * nuevo;
    d.enOferta = nuevo > 0 && nuevo < d.precioCompleto.abs();
    _recalcular(d);
    _emitirLineas();
    return formatoMiles(d.precio);
  }

  void quitarLinea(CartLine d) {
    if (state.lineaSeries == d) cerrarSeries();
    _emitirLineas(state.lineas.where((x) => x != d).toList());
  }

  // ---------------------------------------------------------------- cliente

  void fijarCliente(Cliente c) => state = state.copyWith(cliente: c);

  void quitarCliente() => state = state.copyWith(cliente: null);

  // ----------------------------------------------------------------- series

  String? get errorSeries => errorVentaSeries(state.lineas, modoDevolucion: state.modoDevolucion);

  void abrirSeries(CartLine d) {
    if (!d.requiereSerie || state.modoDevolucion) return;
    state = state.copyWith(lineaSeries: d);
  }

  void cerrarSeries() => state = state.copyWith(lineaSeries: null);

  /// Notifica que las series de una línea cambiaron (se mutan en sitio).
  void seriesCambiaron() => _emitirLineas();

  /// `refrescarDisponibilidadSeries`: marca las unidades que ya no están disponibles.
  Future<void> refrescarDisponibilidadSeries() async {
    final consultas = [
      for (final d in state.lineas)
        for (final s in d.series) (linea: d, serie: s)
    ];
    if (consultas.isEmpty) return;
    try {
      final resp = await Future.wait(consultas.map((c) =>
          _repo.seriesDisponibles(c.linea.articuloId, numeroSerie: c.serie.numeroSerie, page: 1, size: 1)));
      var hubo = false;
      for (var i = 0; i < resp.length; i++) {
        final actual = consultas[i].serie;
        final items = resp[i].data?.items ?? const <SerieDisponible>[];
        actual.invalidada = !resp[i].success ||
            !items.any((s) => s.articuloSerieId == actual.articuloSerieId && s.numeroSerie == actual.numeroSerie);
        hubo = hubo || actual.invalidada;
      }
      if (hubo) {
        _aviso.advertencia('Alguna unidad seleccionada ya no está disponible. Revise las series antes de cobrar.');
      }
      _emitirLineas();
    } on ApiException {
      _aviso.advertencia('No se pudo actualizar la disponibilidad de las series seleccionadas.');
    }
  }

  void consumirMensajeArticulo() => state = state.copyWith(mensajeArticulo: null);

  // ------------------------------------------------------------------ cobro

  /// `openCobrar` para una venta normal. Devuelve true si se puede mostrar el diálogo.
  Future<bool> abrirCobro() async {
    if (state.cotizacionCargando) return false;
    if (state.cotizacionPos != null) {
      if (cotizacionCoincide) {
        if (!_validarCotizacionCobro()) return false;
      } else {
        _aviso.advertencia('El carrito difiere de la cotización cargada; la venta se registrará sin convertirla.');
      }
    }
    await restaurarPendiente();
    if (state.ventaPendiente != null) {
      _aviso.advertencia('Existe una venta con resultado pendiente. Consulte o reintente esa misma operación.');
      return false;
    }
    if (state.loteCobrarBloqueado) {
      _aviso.error(state.loteMensaje.isEmpty ? 'No existe lote, creelo para continuar' : state.loteMensaje);
      return false;
    }
    final err = errorSeries;
    if (err != null) {
      _aviso.error(err);
      final pendiente = state.lineas
          .where((d) => d.requiereSerie && (d.series.length != d.cantidad.abs() || d.series.any((s) => s.invalidada)))
          .firstOrNull;
      if (pendiente != null) abrirSeries(pendiente);
      return false;
    }
    await _cargarFormasPago();
    return true;
  }

  Future<void> _cargarFormasPago() async {
    cancelarVentaCredito();
    state = state.copyWith(cargandoFormasPago: true);
    try {
      final r = await _repo.formasPago();
      if (!r.success) {
        state = state.copyWith(formasPago: const []);
        _aviso.error(r.message ?? 'No fue posible obtener las formas de pago.');
      } else {
        state = state.copyWith(formasPago: r.data ?? const []);
      }
    } on ApiException catch (e) {
      state = state.copyWith(formasPago: const []);
      _aviso.error(e.message);
    } finally {
      state = state.copyWith(cargandoFormasPago: false);
    }
  }

  void setImporteFormaPago(FormaPagoPos fp, double valor) {
    fp.total = valor;
    state = state.copyWith(formasPago: List.of(state.formasPago));
  }

  double get totalCobrado => VentaBuilder.totalCobrado(state.formasPago);
  double get cambio => round2(totalCobrado - state.total);
  double get cambioDisplay => cambio.abs();

  void cerrarCobro() {
    cancelarVentaCredito();
    for (final fp in state.formasPago) {
      fp.total = 0;
    }
    state = state.copyWith(formasPago: List.of(state.formasPago));
  }

  /// `aceptarCobro` (venta ordinaria).
  Future<void> aceptarCobro() async {
    if (state.guardandoVenta || state.cotizacionCargando) return;
    if (state.esMovimiento) {
      await _guardarDesembolso();
      return;
    }
    if (state.cotizacionPos != null && cotizacionCoincide && !_validarCotizacionCobro()) return;
    await restaurarPendiente();
    if (state.ventaPendiente != null) {
      state = state.copyWith(
          ventaMensaje:
              'Existe una venta con resultado pendiente. Consulte o reintente esa misma operación antes de cobrar otra.');
      await consultarPendiente();
      return;
    }
    final err = errorSeries;
    if (err != null) {
      _aviso.error(err);
      await refrescarDisponibilidadSeries();
      return;
    }

    final esCredito = state.ventaCreditoActiva;
    if (esCredito) {
      final error = _errorVentaCredito();
      if (error != null) {
        _aviso.error(error);
        return;
      }
    }

    final body = VentaBuilder.construir(DatosVenta(
      formaPagoCredito: esCredito ? formaPagoCredito : null,
      lineas: state.lineas,
      formasPago: state.formasPago,
      loteId: state.loteId,
      usuarioId: _usuarioId,
      login: _login,
      cliente: state.cliente,
      modoDevolucion: state.modoDevolucion,
      idRecuperacion: state.idRecuperacion,
      comentarios: state.comentariosRecuperacion,
      referencia: state.referenciaRecuperacion,
      formaPagoCambioId: _configuracion?.formaPagoIdCambioPorDefecto,
      cotizacion: state.cotizacionPos != null && cotizacionCoincide ? state.cotizacionPos!.cotizacion : null,
    ));

    final solicitudId = const Uuid().v4();
    final pendiente = VentaPendiente(
      usuarioId: _usuarioId,
      solicitudId: solicitudId,
      body: {'solicitudId': solicitudId, ...body},
    );
    if (!await _store.guardar(pendiente)) {
      _aviso.error('No se pudo conservar la venta para recuperación. No se envió el cobro.');
      return;
    }
    _reintentos = 0;
    state = state.copyWith(ventaPendiente: pendiente, ventaBloqueada: false);
    await _enviar(pendiente);
  }

  /// `enviarVentaSolicitud`.
  Future<void> _enviar(VentaPendiente pendiente) async {
    if (state.guardandoVenta || state.ventaBloqueada) return;
    if (pendiente.body['cotizacionId'] != null &&
        (!_permisoCotizacion('convertir') || !_tiene(PermisosPos.cobrar))) {
      _aviso.error(
          'Se requieren permisos de conversión y cobro para enviar esta venta. Consulte el resultado pendiente antes de abandonarla.');
      return;
    }
    _timerReintento?.cancel();
    _timerReintento = null;
    state = state.copyWith(guardandoVenta: true, ventaMensaje: '');
    VentaRespuesta? res;
    ApiException? error;
    try {
      res = await _repo.guardarVenta(pendiente.body);
    } on ApiException catch (e) {
      error = e;
    }
    // Liberar el candado ANTES de consultar/reintentar (consultar lo exige).
    state = state.copyWith(guardandoVenta: false);

    if (res != null) {
      if (res.success) {
        await _confirmada(res.transaccionId, pendiente);
        return;
      }
      if (pendiente.body['cotizacionId'] != null && res.codigos.contains('CONFLICTO_CONCURRENCIA')) {
        await consultarPendiente();
        return;
      }
      _marcarCotizacionRechazada(pendiente, res.codigos);
      if (res.codigos.contains('SOLICITUD_REUTILIZADA')) {
        _bloquearSolicitud(res.message);
        return;
      }
      await _descartarPendiente(pendiente);
      _aviso.error(res.message ?? 'No fue posible guardar la venta.');
      await refrescarDisponibilidadSeries();
      if (state.ventaCreditoActiva) unawaited(cargarCreditoCliente());
      return;
    }

    final e = error!;
    if (pendiente.body['cotizacionId'] != null) {
      _marcarCotizacionRechazada(pendiente, e.codigos, enConflictoDeContenido: 'El backend rechazó el contenido: no coincide con la cotización. No reintente alterando el documento.');
      if (e.statusCode == 403 || e.codigos.contains('COTIZACION_NO_ENCONTRADA')) {
        await _descartarPendiente(pendiente);
        _aviso.error(e.message);
        return;
      }
    }
    if (e.codigos.contains('SOLICITUD_REUTILIZADA')) {
      _bloquearSolicitud(e.message);
      return;
    }
    if (e.codigos.contains('CONFLICTO_CONCURRENCIA')) {
      state = state.copyWith(ventaMensaje: '${e.message} Se reintentará la misma solicitud.');
      await consultarPendiente();
      return;
    }
    if (e.statusCode == 400 || e.statusCode == 409) {
      await _descartarPendiente(pendiente);
      _aviso.error(e.message);
      await refrescarDisponibilidadSeries();
      if (state.ventaCreditoActiva) unawaited(cargarCreditoCliente());
      return;
    }
    final msg = e.statusCode == 401
        ? 'La sesión debe recuperarse con el mismo usuario para confirmar esta venta.'
        : 'Resultado no confirmado. Se conservó el UUID y el cuerpo exacto de la venta.';
    state = state.copyWith(ventaMensaje: msg);
    _aviso.error(msg);
    if (e.statusCode != 401) await consultarPendiente();
  }

  void _bloquearSolicitud(String? mensaje) {
    final m = mensaje ?? 'La solicitud fue reutilizada con contenido diferente y requiere revisión manual.';
    state = state.copyWith(ventaBloqueada: true, ventaMensaje: m);
    _aviso.error(m);
  }

  Future<void> _descartarPendiente(VentaPendiente p) async {
    _timerReintento?.cancel();
    _timerReintento = null;
    await _store.borrar(p.usuarioId);
    _reintentos = 0;
    state = state.copyWith(ventaPendiente: null, ventaMensaje: '', ventaBloqueada: false);
  }

  /// `consultarVentaSolicitudPendiente`.
  Future<void> consultarPendiente() async {
    final pendiente = state.ventaPendiente;
    if (pendiente == null || state.ventaConsultando || state.guardandoVenta) return;
    state = state.copyWith(ventaConsultando: true);
    try {
      final r = await _repo.ventaPorSolicitud(pendiente.solicitudId);
      if (r.success && r.transaccionId > 0) {
        state = state.copyWith(ventaConsultando: false);
        await _confirmada(r.transaccionId, pendiente);
        return;
      }
      state = state.copyWith(ventaMensaje: r.message ?? 'La solicitud todavía no tiene una venta confirmada.');
      _programarReintento();
    } on ApiException catch (e) {
      if (pendiente.body['cotizacionId'] != null && e.statusCode == 403) {
        final m = e.message.isEmpty ? 'Permiso requerido para consultar la venta pendiente.' : e.message;
        state = state.copyWith(ventaMensaje: m);
        _aviso.error(m);
      } else if (e.codigos.contains('SOLICITUD_REUTILIZADA')) {
        _bloquearSolicitud(e.message);
      } else if (e.statusCode == 401) {
        const m = 'La sesión debe recuperarse con el mismo usuario para confirmar esta venta.';
        state = state.copyWith(ventaMensaje: m);
        _aviso.advertencia(m);
      } else {
        state = state.copyWith(
          ventaMensaje: (e.statusCode == 404 || e.codigos.contains('SOLICITUD_NO_CONFIRMADA'))
              ? 'La solicitud aún no está confirmada. Se reintentará el mismo envío.'
              : 'No fue posible consultar la solicitud. Se conservará la venta pendiente.',
        );
        _programarReintento();
      }
    } finally {
      state = state.copyWith(ventaConsultando: false);
    }
  }

  void _programarReintento() {
    final p = state.ventaPendiente;
    if (p == null || state.ventaBloqueada || _timerReintento != null) return;
    _reintentos++;
    if (_reintentos > 5) {
      state = state.copyWith(
          ventaMensaje:
              'La venta sigue sin confirmarse. Use Reintentar misma venta o revise el caso antes de cobrar otra.');
      return;
    }
    const esperas = [2000, 5000, 10000, 20000, 30000];
    _timerReintento = Timer(Duration(milliseconds: esperas[(_reintentos - 1).clamp(0, 4)]), () {
      _timerReintento = null;
      if (state.ventaPendiente?.solicitudId == p.solicitudId) _enviar(p);
    });
  }

  Future<void> reintentarPendiente() async {
    final p = state.ventaPendiente;
    if (p == null || state.ventaBloqueada || state.guardandoVenta || state.ventaConsultando) return;
    await _enviar(p);
  }

  /// `restaurarVentaSolicitudPendiente`: recupera una venta no confirmada guardada en disco.
  Future<void> restaurarPendiente() async {
    final uid = _usuarioId;
    if (uid == 0 || state.ventaPendiente != null) return;
    final r = await _store.leer(uid);
    if (r.venta != null) {
      state = state.copyWith(
          ventaPendiente: r.venta, ventaMensaje: 'Hay una venta conservada con resultado pendiente de confirmación.');
    } else if (r.corrupto) {
      state = state.copyWith(
          ventaMensaje:
              'No se pudo leer la venta pendiente conservada. No inicie otra venta sin revisar la operación anterior.');
    }
  }

  /// `procesarVentaConfirmada`.
  Future<void> _confirmada(int transaccionId, VentaPendiente pendiente) async {
    final body = pendiente.body;
    final lote = body['lotePos'] as Map?;
    final cambio = ((lote?['totalCambio'] as num?) ?? 0).toDouble().abs();
    final pagos = (body['formaPagoIngreso'] as List?) ?? const [];
    final fpCambio = pagos.cast<Map>().where((fp) => ((fp['total'] as num?) ?? 0) < 0).firstOrNull;
    final loteId = ((lote?['id'] as num?)?.toInt()) ?? state.loteId;

    await _descartarPendiente(pendiente);
    state = state.copyWith(
      transaccionOk: TransaccionOk(
        transaccionId: transaccionId,
        cambio: cambio,
        formaPagoCambio: ((fpCambio?['descripcion'] as String?) ?? '').trim(),
      ),
    );
    if (transaccionId > 0) unawaited(_cargarSeriesVenta(transaccionId));
    unawaited(_imprimirAutomatico(loteId));
  }

  Future<void> _cargarSeriesVenta(int id) async {
    try {
      final r = await _repo.seriesVenta(id);
      final ok = state.transaccionOk;
      if (r.success && ok != null && ok.transaccionId == id) {
        state = state.copyWith(transaccionOk: ok.conSeries(r.data ?? const []));
      }
    } on ApiException {
      _aviso.advertencia('Venta registrada. No fue posible consultar las series/garantías de la factura.');
    }
  }

  /// Resultado de un abono/devolución de crédito (reutiliza el modal "Enviar Transacción").
  /// El comprobante queda en el Diario del lote: se imprime como el último ticket.
  void mostrarResultadoCredito({
    required String mensaje,
    required double cambio,
    required String formaPago,
    required int loteId,
  }) {
    state = state.copyWith(
      transaccionOk: TransaccionOk(
        transaccionId: 0,
        cambio: cambio.abs(),
        formaPagoCambio: formaPago,
        mensaje: mensaje,
        limpiarCarrito: false,
      ),
    );
    unawaited(_imprimirAutomatico(loteId == 0 ? state.loteId : loteId));
  }

  /// `closeTransaccionOk`: deja el POS listo para la siguiente venta.
  void cerrarTransaccionOk() {
    if (state.transaccionOk?.limpiarCarrito == false) {
      // Abono/devolución de crédito: solo se cierra el resultado, el carrito sigue intacto.
      state = state.copyWith(transaccionOk: null);
      return;
    }
    cancelarVentaCredito();
    for (final fp in state.formasPago) {
      fp.total = 0;
    }
    state = state.copyWith(
      transaccionOk: null,
      lineas: const [],
      lineaSeries: null,
      cliente: null,
      cotizacionPos: null,
      cotizacionConflictos: const [],
      modoDevolucion: false,
      tituloHeader: 'Ventas',
      idRecuperacion: null,
      referenciaRecuperacion: '',
      comentariosRecuperacion: '',
      formasPago: List.of(state.formasPago),
    );
  }

  /// `limpiarPos`: devuelve el POS a su estado inicial (operación local).
  Future<void> limpiar(Confirmar confirmar) async {
    if (state.guardandoVenta || state.cotizacionCargando) return;
    await restaurarPendiente();
    if (state.ventaPendiente != null) {
      _aviso.error('Existe una venta con resultado pendiente. Resuélvala antes de limpiar el POS.');
      return;
    }
    final hayContenido = state.lineas.isNotEmpty ||
        state.cliente != null ||
        state.cotizacionPos != null ||
        state.modoDevolucion ||
        state.idRecuperacion != null;
    if (hayContenido) {
      final ok = await confirmar(
        titulo: 'Limpiar POS',
        mensaje: 'Se descartará el contenido actual del POS (artículos, cliente y cotización cargada). ¿Desea continuar?',
        confirmar: 'Limpiar',
        advertencia: true,
      );
      if (!ok) return;
    }
    cerrarTransaccionOk();
  }


  // ------------------------------------------------------------------- caja

  bool _tiene(String codigo) => ref.read(authControllerProvider).tiene(codigo);

  /// `aceptarCantidadesApertura/Cierre`. Devuelve true si se guardó.
  Future<bool> guardarCantidadLote({required bool apertura, required double total}) async {
    final permiso = apertura ? PermisosPos.cajaAbrir : PermisosPos.cajaCerrar;
    if (!_tiene(permiso)) {
      _aviso.error(
          'No tienes permiso para introducir cantidades de ${apertura ? 'apertura' : 'cierre'} ($permiso).');
      return false;
    }
    if (state.loteId == 0) {
      _aviso.error('No hay un lote abierto para registrar cantidades de ${apertura ? 'apertura' : 'cierre'}.');
      return false;
    }
    try {
      final v = round2(total);
      final r = apertura
          ? await _repo.actualizarTotalApertura(state.loteId, v)
          : await _repo.actualizarTotalCierre(state.loteId, v);
      if (!r.success) {
        _aviso.error(r.message ??
            'No fue posible actualizar el total de ${apertura ? 'apertura' : 'cierre'}.');
        return false;
      }
      _aviso.exito(r.message ?? 'Total de ${apertura ? 'apertura' : 'cierre'} actualizado.');
      return true;
    } on ApiException catch (e) {
      _aviso.error(e.message);
      return false;
    }
  }

  /// `aceptarCerrarLote`: abrir (nuevo lote) o cerrar (Z + nuevo lote). Devuelve true si el
  /// lote nuevo quedó creado (la UI cierra el modal).
  ///
  /// [ingresarCantidad] abre el diálogo de cantidades (que guarda con [guardarCantidadLote]) y
  /// devuelve true si se guardó; false si se canceló o falló.
  Future<bool> ejecutarLote({
    required bool cierre,
    required Future<bool> Function(bool apertura) ingresarCantidad,
    required Confirmar confirmar,
  }) async {
    final permiso = cierre ? PermisosPos.cajaGenerarZ : PermisosPos.cajaAbrir;
    if (!_tiene(permiso)) {
      _aviso.error('No tienes permiso para ${cierre ? 'cerrar' : 'abrir'} caja ($permiso).');
      return false;
    }
    if (cierre && state.loteId != 0) {
      var preguntoApertura = false, preguntoCierre = false;
      for (var vuelta = 0; vuelta < 4; vuelta++) {
        LoteTotales totales;
        try {
          final r = await _repo.totalesLote(state.loteId);
          if (!r.success || r.data == null) {
            _aviso.error(r.message ?? 'No fue posible obtener los totales del lote.');
            return false;
          }
          totales = r.data!;
        } on ApiException {
          _aviso.error('No fue posible obtener los totales del lote.');
          return false;
        }
        Future<bool?> revisar(bool apertura) async {
          final ingresar = await confirmar(
            titulo: 'Cantidades de ${apertura ? 'apertura' : 'cierre'}',
            mensaje:
                'No hay cantidades de ${apertura ? 'apertura' : 'cierre'} ingresadas. Desea ingresarlas?',
            confirmar: 'Sí',
            cancelar: 'No',
          );
          if (!ingresar) return null; // sigue con el cierre
          return ingresarCantidad(apertura); // false: cancelado, se aborta el cierre
        }

        if (totales.totalApertura == 0 && !preguntoApertura) {
          preguntoApertura = true;
          final r = await revisar(true);
          if (r == false) return false;
          if (r == true) continue; // re-verifica
        }
        if (totales.totalCierre == 0 && !preguntoCierre) {
          preguntoCierre = true;
          final r = await revisar(false);
          if (r == false) return false;
          if (r == true) continue;
        }
        break;
      }
    }
    return _generarLote(confirmar);
  }

  Future<bool> _generarLote(Confirmar confirmar) async {
    final ok = await confirmar(
      titulo: 'Confirmar',
      mensaje: 'Esta seguro de generar el cierre del lote?',
      confirmar: 'Aceptar',
    );
    if (!ok) return false;
    final terminalId = state.terminal?.id ?? 0;
    if (terminalId == 0) {
      _aviso.error('La terminal no existe en la base de datos');
      return false;
    }
    try {
      final r = await _repo.crearLote(terminalId, _usuarioId);
      final id = r.data ?? 0;
      if (!r.success || id == 0) {
        _aviso.error(r.message ?? 'No fue posible crear el lote.');
        return false;
      }
      state = state.copyWith(loteId: id, loteMensaje: '');
      _aviso.exito(r.message ?? 'Lote creado.');
      return true;
    } on ApiException {
      _aviso.error('No fue posible crear el lote.');
      return false;
    }
  }

  // ------------------------------------------------------------ movimientos

  /// Elige retiro (1) o gasto (2): el encabezado cambia y queda un borrador.
  void iniciarMovimiento(int tipo) {
    final m = MovimientoCaja(tipo: tipo);
    state = state.copyWith(movimiento: m, tituloHeader: m.titulo);
  }

  /// Cancelar el movimiento (corrige el defecto de la web, que dejaba el título pegado).
  void cancelarMovimiento() {
    if (state.movimiento == null) return;
    state = state.copyWith(
      movimiento: null,
      tituloHeader: state.modoDevolucion ? 'Devolución' : 'Ventas',
    );
  }

  void actualizarMovimiento(MovimientoCaja m) => state = state.copyWith(movimiento: m);

  Future<List<FlujoCajaTipo>?> cargarMotivos(int tipo) async {
    try {
      final r = await _repo.motivosCaja(tipo);
      if (!r.success) {
        _aviso.error(r.message ?? 'No fue posible obtener los motivos.');
        return null;
      }
      return r.data ?? const [];
    } on ApiException catch (e) {
      _aviso.error(e.message);
      return null;
    }
  }

  FormaPagoPos? _formaPagoMovimiento() {
    final candidatas = state.formasPago.where((f) => !f.esCredito).toList();
    final defId = _configuracion?.formaPagoIdPorDefecto ?? 0;
    if (defId != 0) return candidatas.where((f) => f.id == defId).firstOrNull;
    return candidatas.firstOrNull;
  }

  /// `openCobrar(prefill)`: abre el cobro del movimiento con el importe prellenado.
  Future<bool> abrirCobroMovimiento() async {
    final m = state.movimiento;
    if (m == null) return false;
    if (state.loteCobrarBloqueado) {
      _aviso.error(state.loteMensaje.isEmpty ? 'No existe lote, creelo para continuar' : state.loteMensaje);
      return false;
    }
    await _cargarFormasPago();
    final destino = _formaPagoMovimiento();
    for (final f in state.formasPago) {
      f.total = identical(f, destino) ? m.monto : 0;
    }
    state = state.copyWith(
      formasPago: List.of(state.formasPago),
      movimiento: m.copyWith(formaPago: destino?.descripcion.trim() ?? m.formaPago),
    );
    return true;
  }

  Future<void> _guardarDesembolso() async {
    final m = state.movimiento;
    if (m == null || m.flujoCajaTipoId == 0) {
      _aviso.error('No existe información de desembolso. Selecciona un motivo.');
      return;
    }
    state = state.copyWith(guardandoVenta: true);
    try {
      final r = await _repo.guardarDesembolso(m.toRequest(state.loteId, _usuarioId));
      if (!r.success) {
        _aviso.error(r.message ?? 'No fue posible guardar el desembolso.');
        return;
      }
      _aviso.exito(r.message ?? 'Desembolso guardado correctamente.');
      cerrarTransaccionOk(); // como `resetPosAfterDesembolso`
      state = state.copyWith(movimiento: null);
    } on ApiException {
      _aviso.error('No fue posible guardar el desembolso.');
    } finally {
      state = state.copyWith(guardandoVenta: false);
    }
  }

  // ----------------------------------------------------------------- bloqueo

  bool bloquear() {
    if (state.guardandoVenta) return false;
    state = state.copyWith(bloqueado: true, modoSeguridad: false);
    return true;
  }

  void desbloquear() => state = state.copyWith(bloqueado: false);



  // ------------------------------------------------------- venta a crédito

  int _creditoSeq = 0;

  FormaPagoPos? get formaPagoCredito => state.formasPago.where((f) => f.esCredito).firstOrNull;

  /// Cliente efectivo del crédito: el de la cotización mientras el carrito no se haya modificado.
  int? get _clienteCreditoId {
    final cot = state.cotizacionPos;
    final id = (cot != null && cotizacionCoincide ? cot.cotizacion.clienteId : state.cliente?.id) ?? 0;
    return id > 0 ? id : null;
  }

  /// Nombre del cliente a mostrar en el panel de crédito.
  String get creditoClienteNombre {
    final cot = state.cotizacionPos;
    if (cot != null && cotizacionCoincide) return cot.cotizacion.nombreCliente.trim();
    return state.cliente?.nombreCompleto ?? '';
  }

  bool get puedeSeleccionarCredito {
    if (!_tiene(PermisosPos.creditoVender)) return false;
    if (state.modoDevolucion || state.idRecuperacion != null || state.esMovimiento) return false;
    return !state.creditoCargando && !state.guardandoVenta;
  }

  void alternarVentaCredito() {
    if (state.ventaCreditoActiva) {
      cancelarVentaCredito();
      return;
    }
    if (!puedeSeleccionarCredito) return;
    if (state.formasPago.any((f) => !f.esCredito && f.total > 0)) {
      _aviso.advertencia('Limpia los pagos capturados antes de seleccionar Crédito.');
      return;
    }
    if (_clienteCreditoId == null) {
      _aviso.error('Seleccione un cliente para vender a crédito.');
      return;
    }
    if (!_tiene(PermisosPos.creditoConsultar)) {
      _aviso.error('No tienes permiso para consultar el crédito del cliente (credito.consultar).');
      return;
    }
    state = state.copyWith(ventaCreditoActiva: true);
    unawaited(cargarCreditoCliente());
  }

  Future<void> cargarCreditoCliente() async {
    final id = _clienteCreditoId;
    if (id == null) return;
    final seq = ++_creditoSeq;
    state = state.copyWith(creditoCargando: true, creditoError: '');
    try {
      final r = await _repo.creditoCliente(id);
      if (seq != _creditoSeq) return;
      if (!r.success || r.data == null) {
        state = state.copyWith(
            creditoCliente: null,
            creditoCargando: false,
            creditoError: r.message ?? 'No fue posible consultar el crédito del cliente.');
        return;
      }
      state = state.copyWith(creditoCliente: r.data, creditoCargando: false);
    } on ApiException catch (e) {
      if (seq != _creditoSeq) return;
      state = state.copyWith(creditoCliente: null, creditoCargando: false, creditoError: e.message);
    }
  }

  void cancelarVentaCredito() {
    _creditoSeq++;
    state = state.copyWith(
        ventaCreditoActiva: false, creditoCliente: null, creditoCargando: false, creditoError: '');
  }

  /// Equivale a `puedeConfirmarCredito` del modal.
  bool get puedeConfirmarCredito {
    final c = state.creditoCliente;
    return state.ventaCreditoActiva &&
        !state.creditoCargando &&
        c != null &&
        c.creditoHabilitado &&
        c.ventasCreditoDisponibles != false &&
        round2(state.total) > 0 &&
        c.disponible >= round2(state.total);
  }

  /// `validarVentaCredito`: devuelve el mensaje de error o null si todo está en orden.
  String? _errorVentaCredito() {
    if (formaPagoCredito == null) return 'La forma de pago de crédito no está disponible en el catálogo.';
    if (state.modoDevolucion || state.idRecuperacion != null || state.esMovimiento) {
      return 'El crédito no está disponible para esta operación.';
    }
    if (!_tiene(PermisosPos.creditoVender)) return 'No tienes permiso para vender a crédito (credito.vender).';
    final id = _clienteCreditoId;
    if (id == null) return 'Seleccione un cliente para vender a crédito.';
    if (state.formasPago.any((f) => !f.esCredito && f.total > 0)) {
      return 'Limpia los pagos capturados antes de vender a crédito.';
    }
    final total = round2(state.total);
    if (!(total > 0)) return 'El total de la venta debe ser positivo.';
    final c = state.creditoCliente;
    if (c == null || c.clienteId != id) {
      return 'No se pudo consultar el crédito del cliente. Vuelve a seleccionar Crédito.';
    }
    if (!c.creditoHabilitado) return 'El cliente ya no tiene el crédito habilitado.';
    if (c.ventasCreditoDisponibles == false) return 'Las ventas a crédito no están disponibles en este momento.';
    if (c.disponible < total) return 'El total supera el crédito disponible del cliente.';
    return null;
  }

  // ----------------------------------------------- fase 4: devolución / espera

  /// F12 (`toggleDevolucion`).
  void alternarDevolucion() {
    if (!_tiene(PermisosPos.devoluciones)) {
      _aviso.error('No tienes permiso para realizar devoluciones (${PermisosPos.devoluciones}).');
      return;
    }
    if (!state.modoDevolucion && state.lineas.any((d) => d.requiereSerie)) {
      _aviso.error('No se pueden mezclar devoluciones con ventas serializadas. Quite las unidades con serie.');
      return;
    }
    final nuevo = !state.modoDevolucion;
    state = state.copyWith(modoDevolucion: nuevo, tituloHeader: nuevo ? 'Devolución' : 'Ventas');
  }

  /// Hay algo que una restauración pisaría.
  bool get hayCarritoActivo =>
      state.lineas.isNotEmpty ||
      state.cliente != null ||
      state.cotizacionPos != null ||
      state.modoDevolucion ||
      state.idRecuperacion != null;

  bool _guardandoEspera = false;

  /// `onEnEsperaClick`: valida que se pueda poner en espera. Devuelve true si se puede abrir el diálogo.
  Future<bool> puedePonerEnEspera() async {
    if (!_tiene(PermisosPos.enEspera)) {
      _aviso.error('No tienes permiso para poner facturas en espera (${PermisosPos.enEspera}).');
      return false;
    }
    await restaurarPendiente();
    if (state.guardandoVenta || state.ventaPendiente != null || _guardandoEspera) return false;
    if (state.modoDevolucion || state.idRecuperacion != null || state.esMovimiento) {
      _aviso.advertencia('Solo un carrito de venta normal puede ponerse en espera.');
      return false;
    }
    if (state.lineas.isEmpty) {
      _aviso.advertencia('Agregue artículos al carrito antes de ponerlo en espera.');
      return false;
    }
    return true;
  }

  /// `confirmarEnEspera`. Devuelve true si quedó guardada (el carrito se limpia).
  Future<bool> ponerEnEspera(String referenciaRaw) async {
    final referencia = referenciaRaw.trim();
    if (referencia.isEmpty) return false;
    if (referencia.length > 200) {
      _aviso.error('La referencia no puede exceder 200 caracteres.');
      return false;
    }
    if (_guardandoEspera || state.lineas.isEmpty) return false;
    final cliente = state.cliente;
    final nombreCliente = cliente?.nombreCompleto;
    final login = _login.trim();
    final body = {
      'referencia': referencia,
      'clienteId': cliente != null && cliente.id != 0 ? cliente.id : null,
      'nombreCliente': nombreCliente == null || nombreCliente.isEmpty
          ? null
          : (nombreCliente.length > 200 ? nombreCliente.substring(0, 200) : nombreCliente),
      'usuarioId': _usuarioId == 0 ? null : _usuarioId,
      'usuarioNombre': login.isEmpty ? null : (login.length > 100 ? login.substring(0, 100) : login),
      'terminalId': state.terminal?.id,
      'loteId': state.loteId == 0 ? null : state.loteId,
      'total': round2(state.total),
      'cantidadLineas': state.lineas.length,
      'payload': EsperaSnapshot(cliente: cliente, lineas: state.lineas).toPayload(),
    };
    _guardandoEspera = true;
    try {
      final r = await _repo.guardarEspera(body);
      if (!r.success) {
        _aviso.error(r.message ?? 'No fue posible guardar la factura en espera.');
        return false;
      }
      _aviso.exito(r.message ?? 'Factura puesta en espera.');
      cerrarTransaccionOk();
      return true;
    } on ApiException catch (e) {
      _aviso.error(e.message);
      return false;
    } finally {
      _guardandoEspera = false;
    }
  }

  Future<List<FacturaEsperaItem>?> listarEspera() async {
    try {
      final r = await _repo.listarEspera();
      if (!r.success) {
        _aviso.error(r.message ?? 'No fue posible obtener las facturas en espera.');
        return null;
      }
      return r.data ?? const [];
    } on ApiException catch (e) {
      _aviso.error(e.message);
      return null;
    }
  }

  Future<bool> descartarEspera(int id) async {
    try {
      final r = await _repo.descartarEspera(id);
      if (!r.success) {
        _aviso.error(r.message ?? 'No fue posible descartar la factura en espera.');
        return false;
      }
      _aviso.exito(r.message ?? 'Factura en espera descartada.');
      return true;
    } on ApiException catch (e) {
      _aviso.error(e.message);
      return false;
    }
  }

  Future<FacturaEsperaRecuperada?> esperaPendienteLocal() async {
    final j = await ref.read(esperaPendienteStoreProvider).leer(_usuarioId);
    return j == null ? null : FacturaEsperaRecuperada.fromJson(j);
  }

  Future<bool> _confirmarReemplazo(Confirmar confirmar) async {
    if (!hayCarritoActivo) return true;
    return confirmar(
      titulo: 'Carrito en curso',
      mensaje:
          'El POS tiene un carrito activo. Si desea conservarlo, cancele y póngalo en espera primero. ¿Desea descartarlo y cargar la factura en espera?',
      confirmar: 'Descartar y recuperar',
      advertencia: true,
    );
  }

  /// `recuperarEsperaSeleccionada`. Devuelve true si el carrito quedó restaurado.
  Future<bool> recuperarEspera(FacturaEsperaItem item, Confirmar confirmar) async {
    if (state.guardandoVenta) return false;
    await restaurarPendiente();
    if (state.ventaPendiente != null) {
      _aviso.error('Existe una venta con resultado pendiente. Resuélvala antes de recuperar una factura en espera.');
      return false;
    }
    // La decisión sobre el carrito actual va ANTES del endpoint destructivo.
    if (!await _confirmarReemplazo(confirmar)) return false;
    try {
      final r = await _repo.recuperarEspera(item.id);
      if (!r.success || r.data == null) {
        _aviso.error(r.message ?? 'No fue posible recuperar la factura en espera.');
        return false;
      }
      return await _aplicarEspera(r.data!);
    } on ApiException catch (e) {
      _aviso.error(e.message);
      return false;
    }
  }

  /// Reintenta la restauración de una copia local (el servidor ya la había consumido).
  Future<bool> reintentarEsperaPendiente(Confirmar confirmar) async {
    final data = await esperaPendienteLocal();
    if (data == null || state.guardandoVenta) return false;
    if (!await _confirmarReemplazo(confirmar)) return false;
    return _aplicarEspera(data);
  }

  Future<bool> _aplicarEspera(FacturaEsperaRecuperada data) async {
    final snap = EsperaSnapshot.tryParse(data.payload);
    final store = ref.read(esperaPendienteStoreProvider);
    if (snap == null) {
      await store.guardar(_usuarioId, data.toJson());
      _aviso.error(
          'La factura recuperada no pudo interpretarse. Se conservó una copia local para reintentar la restauración.');
      return false;
    }
    for (final fp in state.formasPago) {
      fp.total = 0;
    }
    final nombre = snap.cliente != null ? snap.cliente!.nombreCompleto : (data.nombreCliente ?? '').trim();
    final clienteId = (snap.cliente?.id ?? data.clienteId) ?? 0;
    state = state.copyWith(
      lineas: snap.lineas,
      lineaSeries: null,
      cotizacionPos: null,
      cotizacionConflictos: const [],
      modoDevolucion: false,
      tituloHeader: 'Ventas',
      idRecuperacion: null,
      referenciaRecuperacion: '',
      comentariosRecuperacion: '',
      movimiento: null,
      formasPago: List.of(state.formasPago),
      cliente: clienteId != 0 ? (snap.cliente ?? clienteMinimo(clienteId, nombre)) : null,
    );
    await store.borrar(_usuarioId);
    _aviso.exito('Factura en espera "${data.referencia}" recuperada.');
    if (clienteId != 0) unawaited(_refrescarCliente(clienteId));
    return true;
  }

  Future<void> _refrescarCliente(int id) async {
    final c = await _repo.clientePorId(id);
    if (c != null && state.cliente?.id == id) state = state.copyWith(cliente: c);
  }

  Future<Pagina<TransaccionListItem>?> buscarTransacciones(String inicio, String fin, int pagina) async {
    try {
      return await _repo.buscarTransacciones('${inicio}T00:00:00', '${fin}T23:59:59.9999999', pagina, 10);
    } on ApiException catch (e) {
      _aviso.error(e.message);
      return null;
    }
  }

  /// `seleccionarTransaccionRecuperar`: carga la transacción como devolución. true si se cargó.
  Future<bool> recuperarComoDevolucion(TransaccionListItem t, Confirmar confirmar) async {
    if (state.lineas.isNotEmpty || state.cliente != null) {
      final ok = await confirmar(
        titulo: 'Recuperar transacción',
        mensaje: 'El POS tiene una venta en curso. ¿Desea reemplazarla por la transacción recuperada?',
        advertencia: true,
      );
      if (!ok) return false;
    }
    TransaccionRecuperada data;
    try {
      final r = await _repo.recuperarTransaccion(t.id);
      if (!r.success || r.data == null) {
        _aviso.error(r.message ?? 'No fue posible recuperar la transacción.');
        return false;
      }
      data = r.data!;
    } on ApiException catch (e) {
      _aviso.error(e.message);
      return false;
    }
    if (data.detalles.isEmpty) {
      _aviso.error('La transacción recuperada no contiene detalles.');
      return false;
    }
    // Las unidades serializadas se devuelven en otro flujo (no mezclar).
    var serializada = data.detalles.any((d) => d.requiereSerie == true);
    if (!serializada) {
      final ids = {
        for (final d in data.detalles)
          if (d.requiereSerie != false && d.articuloId > 0) d.articuloId
      };
      for (final id in ids) {
        final r = await _repo.requiereSerie(id);
        if (r == null) {
          _aviso.error('No fue posible verificar si la transacción contiene unidades serializadas.');
          return false;
        }
        if (r) serializada = true;
      }
    }
    if (serializada) {
      _aviso.error('La devolución de unidades serializadas pertenece a un bloque posterior. No se cargó la transacción.');
      return false;
    }
    await _cargarDevolucion(data);
    return true;
  }

  double _negativo(double v) => v == 0 ? 0 : -v.abs();

  Future<void> _cargarDevolucion(TransaccionRecuperada data) async {
    for (final fp in state.formasPago) {
      fp.total = 0;
    }
    state = state.copyWith(
      modoDevolucion: true,
      tituloHeader: 'Devolución',
      cotizacionPos: null,
      cotizacionConflictos: const [],
      idRecuperacion: data.id,
      comentariosRecuperacion: data.comentarios,
      referenciaRecuperacion: 'Devolución de factura #${data.id ?? ''}',
      movimiento: null,
      lineaSeries: null,
      cliente: null,
      formasPago: List.of(state.formasPago),
    );
    final lineas = [
      for (final d in data.detalles)
        CartLine(
          articuloId: d.articuloId,
          codigo: d.codigo,
          descripcion: d.descripcion,
          precio: _negativo(d.precio),
          precioCompleto: _negativo(d.precioCompleto),
          costo: _negativo(d.costo),
          impuestoId: d.impuestoId,
          cantidad: _negativo(d.cantidad),
          comision: _negativo(d.comision),
          vendedorId: d.vendedorId,
        )
    ];
    for (final l in lineas) {
      _recalcular(l);
    }
    state = state.copyWith(lineas: lineas);

    final id = data.clienteId;
    if (id != null && id != 0) {
      state = state.copyWith(cliente: clienteMinimo(id, data.nombreCliente));
      unawaited(_refrescarCliente(id));
    } else if (data.nombreCliente.isNotEmpty) {
      state = state.copyWith(cliente: clienteMinimo(null, data.nombreCliente));
    }
  }

  // ------------------------------------------------------- artículo (info)

  /// Consulta fresca para el diálogo "Información de Artículo". Actualiza la existencia de la línea.
  Future<ArticuloPos?> consultarArticulo(CartLine d) async {
    try {
      final r = await _repo.articuloPorCodigo(d.codigo);
      final a = r.data;
      if (a != null) {
        d.existenciaActual = a.disponible;
        _emitirLineas();
      }
      return a;
    } on ApiException {
      return null;
    }
  }

  // ------------------------------------------------------ fase 7: modo seguridad

  /// `toggleModoSeguridad`: solo quien tiene `seguridad.administrar` puede entrar.
  void alternarModoSeguridad() {
    if (state.modoSeguridad) {
      state = state.copyWith(modoSeguridad: false);
      return;
    }
    if (_tiene(PermisosPos.seguridadAdministrar)) state = state.copyWith(modoSeguridad: true);
  }

  void cerrarModoSeguridad() {
    if (state.modoSeguridad) state = state.copyWith(modoSeguridad: false);
  }

  // ------------------------------------------------------- fase 6: cotizaciones

  bool _permisoCotizacion(String accion) => !state.bloqueado && _tiene('cotizaciones.$accion');

  /// El carrito sigue siendo, línea a línea, la cotización cargada (se vende como conversión).
  bool get cotizacionCoincide {
    final r = state.cotizacionPos;
    if (r == null) return false;
    return cotizacionCarritoCoincide(
      r,
      state.lineas,
      totalCarrito: state.total,
      impuestoCarrito: state.impuesto,
      clienteManualId: state.cliente?.id,
    );
  }

  /// El carrito difiere de la cotización: se registrará una venta ordinaria (sin `cotizacionId`).
  bool get cotizacionModificada => state.cotizacionPos != null && !cotizacionCoincide;

  /// `abrirCotizaciones`: valida permisos/estado y, al guardar, arma el borrador desde el carrito.
  /// `abrir` indica si se debe mostrar el diálogo.
  Future<({bool abrir, CrearCotizacion? borrador})> prepararCotizaciones({required bool crear}) async {
    const no = (abrir: false, borrador: null);
    final accion = crear ? 'crear' : 'consultar';
    if (!_permisoCotizacion(accion)) {
      _aviso.error('No tienes permiso para ${crear ? 'guardar' : 'consultar'} cotizaciones (cotizaciones.$accion).');
      return no;
    }
    await restaurarPendiente();
    if (state.guardandoVenta || state.ventaPendiente != null || state.cotizacionCargando) return no;
    if (!crear) return (abrir: true, borrador: null);

    if (state.modoDevolucion || state.idRecuperacion != null || state.esMovimiento || state.lineas.isEmpty) {
      _aviso.advertencia('Use un carrito de venta normal con artículos para emitir una cotización.');
      return no;
    }
    bool dosDec(double n) => n.isFinite && (n * 100 - (n * 100).roundToDouble()).abs() <= 0.000001;
    final invalido = state.lineas.length > 500 ||
        state.lineas.any((d) =>
            !d.cantidad.isFinite ||
            d.cantidad <= 0 ||
            d.precio < 0 ||
            d.precioCompleto < d.precio ||
            !dosDec(d.cantidad) ||
            !dosDec(d.precio) ||
            !dosDec(d.precioCompleto) ||
            (d.requiereSerie && d.cantidad != d.cantidad.truncateToDouble()));
    if (invalido) {
      _aviso.error(
          'Revise cantidades positivas, precios con hasta dos decimales y cantidades enteras para series (máximo 500 líneas).');
      return no;
    }
    return (
      abrir: true,
      borrador: CrearCotizacion(
        clienteId: state.cliente?.id,
        nombreCliente: state.cliente?.nombreCompleto ?? '',
        detalles: [
          for (final d in state.lineas)
            (articuloId: d.articuloId, cantidad: d.cantidad, precioCompleto: d.precioCompleto, precio: d.precio)
        ],
      ),
    );
  }

  /// `cotizacionEmitida`: se guardó el documento; no se registró ninguna venta.
  void cotizacionEmitida(Cotizacion c) {
    state = state.copyWith(transaccionOk: null);
    cerrarTransaccionOk();
    _aviso.exito('Cotización ${c.numero} guardada. No se registró una venta.');
  }

  /// `cargarCotizacionPos`: recupera la cotización, valida su contenido fiscal y la monta en el carrito.
  Future<bool> cargarCotizacionPos(CotizacionRecuperada revision, Confirmar confirmar) async {
    await restaurarPendiente();
    if (!_permisoCotizacion('consultar') ||
        !_permisoCotizacion('convertir') ||
        state.cotizacionCargando ||
        state.guardandoVenta ||
        state.ventaPendiente != null) {
      return false;
    }
    if ((state.lineas.isNotEmpty || state.cliente != null) &&
        !await confirmar(
          titulo: 'Carrito en curso',
          mensaje:
              'El POS tiene un carrito activo. ¿Desea descartarlo y reemplazarlo por la cotización? Cancelar conserva todo el carrito.',
          confirmar: 'Reemplazar carrito',
        )) {
      return false;
    }
    state = state.copyWith(cotizacionCargando: true);
    try {
      final r = await _repo.recuperarCotizacion(revision.cotizacion.id);
      if (!r.success || r.data == null) {
        throw ApiException(r.message ?? 'No fue posible recuperar la cotización.');
      }
      final rev = r.data!;
      final articulos = <int, ArticuloPos>{};
      final errores = <String>[];
      final unicos = {for (final d in rev.cotizacion.detalles) d.articuloId: d}.values.toList();
      for (var i = 0; i < unicos.length; i += 10) {
        await Future.wait(unicos.skip(i).take(10).map((d) async {
          try {
            final a = await _repo.articuloPorCodigo(d.codigo);
            if (a.success && a.data?.id == d.articuloId) {
              articulos[d.articuloId] = a.data!;
            } else {
              errores.add('${d.codigo}: ${a.message ?? 'No se obtuvo el artículo operativo correspondiente.'}');
            }
          } on ApiException catch (e) {
            errores.add('${d.codigo}: ${e.message}');
          }
        }));
      }
      final adaptado = adaptarCotizacionPos(rev, articulos);
      adaptado.conflictos.addAll(errores);
      if (!_permisoCotizacion('convertir') || state.ventaPendiente != null || state.guardandoVenta) return false;
      state = state.copyWith(transaccionOk: null);
      cerrarTransaccionOk();
      state = state.copyWith(
        cotizacionPos: rev,
        cotizacionConflictos: adaptado.conflictos,
        lineas: adaptado.lineas,
      );
      return true;
    } on ApiException catch (e) {
      _aviso.error(e.message.isEmpty
          ? 'No fue posible cargar la cotización. Se conservó el carrito anterior.'
          : '${e.message} Se conservó el carrito anterior.');
      return false;
    } finally {
      state = state.copyWith(cotizacionCargando: false);
    }
  }

  /// `actualizarCotizacionPos`: refresca vigencia y disponibilidad desde el backend.
  Future<void> actualizarCotizacionPos() async {
    final actual = state.cotizacionPos;
    if (actual == null || state.cotizacionCargando || !_permisoCotizacion('consultar')) return;
    final id = actual.cotizacion.id;
    state = state.copyWith(cotizacionCargando: true);
    try {
      final r = await _repo.recuperarCotizacion(id);
      if (!r.success || r.data == null) throw ApiException(r.message ?? 'No se obtuvo la disponibilidad.');
      if (state.cotizacionPos?.cotizacion.id == id) state = state.copyWith(cotizacionPos: r.data);
    } on ApiException catch (e) {
      final cot = state.cotizacionPos;
      if (cot != null && cot.cotizacion.id == id) state = state.copyWith(cotizacionPos: cot.conPuedeConvertirse(false));
      _aviso.error(e.message);
    } finally {
      state = state.copyWith(cotizacionCargando: false);
    }
  }

  /// `abandonarCotizacion`: la quita del POS sin anular ni modificar el documento guardado.
  Future<void> abandonarCotizacion(Confirmar confirmar) async {
    if (state.cotizacionPos == null ||
        state.guardandoVenta ||
        state.ventaPendiente != null ||
        state.cotizacionCargando) {
      return;
    }
    final ok = await confirmar(
      titulo: 'Abandonar cotización',
      mensaje: 'Se quitará del POS sin anular ni modificar el documento guardado.',
    );
    if (!ok) return;
    state = state.copyWith(transaccionOk: null);
    cerrarTransaccionOk();
  }

  /// `validarCotizacionCobro`: solo se cobra como conversión una cotización vigente, disponible y coherente.
  bool _validarCotizacionCobro() {
    final r = state.cotizacionPos;
    if (r == null) return !state.cotizacionCargando;
    final nocobrable = !_permisoCotizacion('convertir') ||
        !_permisoCotizacion('consultar') ||
        r.estadoEfectivo != 'Emitida' ||
        !r.puedeConvertirse ||
        state.cotizacionCargando ||
        state.cotizacionConflictos.isNotEmpty ||
        validarFiscalCotizacion(r.cotizacion).isNotEmpty ||
        state.modoDevolucion ||
        state.idRecuperacion != null ||
        !cotizacionCoincide;
    if (nocobrable) {
      _aviso.error(
          'Cotización no cobrable: revise permisos, estado, disponibilidad o conflictos de contenido/impuestos. No se alterará el documento emitido.');
      return false;
    }
    return true;
  }

  /// El backend rechazó una venta que convierte una cotización: se bloquea el cobro y se refresca.
  void _marcarCotizacionRechazada(
    VentaPendiente pendiente,
    List<String> codigos, {
    String enConflictoDeContenido = 'El contenido no coincide con la cotización emitida. No se cambiará automáticamente.',
  }) {
    final r = state.cotizacionPos;
    if (pendiente.body['cotizacionId'] == null || r == null) return;
    state = state.copyWith(cotizacionPos: r.conPuedeConvertirse(false));
    if (codigos.contains('COTIZACION_NO_VIGENTE') || codigos.contains('COTIZACION_SIN_EXISTENCIA')) {
      unawaited(actualizarCotizacionPos());
    }
    if (codigos.contains('COTIZACION_VENTA_DIFERENTE')) {
      state = state.copyWith(cotizacionConflictos: [enConflictoDeContenido]);
    }
  }

  // ------------------------------------------------------------ fin cotizaciones

  // ------------------------------------------------------------- impresión

  /// `procesarImpresionAutomaticaVenta`: modos 0 = manual, 1 = imprimir, 2 = preguntar.
  Future<void> _imprimirAutomatico(int loteId) async {
    final t = state.terminal;
    if (t == null || loteId == 0) return;
    final trabajos = [
      (etiqueta: 'Impresora 1', nombre: t.impresora1Nombre.trim(), opciones: t.impresora1Opciones),
      (etiqueta: 'Impresora 2', nombre: t.impresora2Nombre.trim(), opciones: t.impresora2Opciones),
    ].where((x) => x.opciones != 0).toList();
    if (trabajos.isEmpty) return;

    for (final x in trabajos.where((x) => x.nombre.isEmpty)) {
      _aviso.advertencia('El nombre de la ${x.etiqueta.toLowerCase()} no está configurado. No se imprimirá el recibo.');
    }
    final aEjecutar = <_Trabajo>[];
    for (final x in trabajos.where((x) => x.nombre.isNotEmpty)) {
      if (x.opciones != 2) {
        aEjecutar.add((etiqueta: x.etiqueta, nombre: x.nombre));
      } else if (confirmarUi != null &&
          await confirmarUi!(titulo: 'Imprimir', mensaje: '¿Desea imprimir el recibo en ${x.etiqueta} (${x.nombre})?')) {
        aEjecutar.add((etiqueta: x.etiqueta, nombre: x.nombre));
      }
    }
    if (aEjecutar.isEmpty) return;
    await _imprimir(loteId, aEjecutar, esError: false);
  }

  /// Botón "Imprimir" del diálogo de transacción OK.
  Future<void> imprimirManual() async {
    if (state.loteId == 0) {
      _aviso.error('No hay una venta activa para imprimir.');
      return;
    }
    final t = state.terminal;
    final trabajos = <_Trabajo>[
      (etiqueta: 'Impresora 1', nombre: (t?.impresora1Nombre ?? '').trim()),
      (etiqueta: 'Impresora 2', nombre: (t?.impresora2Nombre ?? '').trim()),
    ].where((x) => x.nombre.isNotEmpty).toList();
    // Sin impresoras nombradas se usa la predeterminada de Windows.
    await _imprimir(
      state.loteId,
      trabajos.isEmpty ? <_Trabajo>[(etiqueta: 'Impresora predeterminada', nombre: '')] : trabajos,
      esError: true,
    );
  }

  Future<void> _imprimir(int loteId, List<_Trabajo> trabajos, {required bool esError}) async {
    void avisar(String m) => esError ? _aviso.error(m) : _aviso.advertencia(m);
    String html;
    try {
      final r = await _repo.ultimoTicketPorLote(loteId);
      html = r.data ?? '';
      if (!r.success || html.isEmpty) {
        avisar(r.message ?? 'No fue posible obtener el recibo para imprimir.');
        return;
      }
    } on ApiException {
      avisar('No fue posible obtener el recibo para imprimir.');
      return;
    }
    final printer = ref.read(ticketPrinterProvider);
    // Secuencial: una impresora a la vez.
    for (final t in trabajos) {
      try {
        await printer.imprimir(impresora: t.nombre.isEmpty ? null : t.nombre, ticketHtml: html);
      } catch (e) {
        avisar(e is UnsupportedError
            ? '${e.message}'
            : 'No fue posible imprimir en ${t.etiqueta}. Verifique la impresora.');
      }
    }
  }

  String _num(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
}

final posControllerProvider = NotifierProvider<PosController, PosState>(PosController.new);
