import '../data/cotizacion_models.dart';
import '../data/pending_sale_store.dart';
import '../data/pos_models.dart';
import '../domain/cart_line.dart';
import '../domain/pos_calculator.dart';

enum PosArranque { cargando, listo, bloqueado }

/// Resultado mostrado tras una venta confirmada ("Enviar Transacción").
class TransaccionOk {
  const TransaccionOk({
    required this.transaccionId,
    required this.cambio,
    required this.formaPagoCambio,
    this.mensaje = 'Transacción completada.',
    this.series = const [],
    this.limpiarCarrito = true,
  });

  /// false en abonos/devoluciones de crédito: no tocan el carrito en curso.
  final bool limpiarCarrito;
  final int transaccionId;
  final double cambio;
  final String formaPagoCambio;
  final String mensaje;
  final List<SerieVentaFactura> series;

  TransaccionOk conSeries(List<SerieVentaFactura> s) => TransaccionOk(
      transaccionId: transaccionId, cambio: cambio, formaPagoCambio: formaPagoCambio, mensaje: mensaje, series: s, limpiarCarrito: limpiarCarrito);
}

class MensajeArticulo {
  const MensajeArticulo(this.titulo, this.mensaje);
  final String titulo, mensaje;
}

const _sin = Object();

/// Estado completo de la pantalla POS (se amplía por fases).
class PosState {
  const PosState({
    this.arranque = PosArranque.cargando,
    this.mensajeBloqueo = 'Cargando configuración de la terminal...',
    this.terminal,
    this.loteId = 0,
    this.loteMensaje = '',
    this.tienda = '',
    this.impuestoIncluidoEnPrecio = false,
    this.impuestos = const {},
    this.lineas = const [],
    this.modoDevolucion = false,
    this.tituloHeader = 'Ventas',
    this.cliente,
    this.formasPago = const [],
    this.cargandoFormasPago = false,
    this.guardandoVenta = false,
    this.ventaPendiente,
    this.ventaMensaje = '',
    this.ventaBloqueada = false,
    this.ventaConsultando = false,
    this.transaccionOk,
    this.lineaSeries,
    this.mensajeArticulo,
    this.idRecuperacion,
    this.referenciaRecuperacion = '',
    this.comentariosRecuperacion = '',
    this.movimiento,
    this.bloqueado = false,
    this.ventaCreditoActiva = false,
    this.creditoCliente,
    this.creditoCargando = false,
    this.creditoError = '',
    this.cotizacionPos,
    this.cotizacionConflictos = const [],
    this.cotizacionCargando = false,
    this.modoSeguridad = false,
  });

  final PosArranque arranque;
  final String mensajeBloqueo;
  final TerminalPos? terminal;

  /// 0 = no hay lote abierto: el cobro queda bloqueado.
  final int loteId;
  final String loteMensaje;
  final String tienda;
  final bool impuestoIncluidoEnPrecio;
  final Map<int, ImpuestoPos> impuestos;
  final List<CartLine> lineas;
  final bool modoDevolucion;
  final String tituloHeader;
  final Cliente? cliente;

  final List<FormaPagoPos> formasPago;
  final bool cargandoFormasPago;

  // --- Venta e idempotencia
  final bool guardandoVenta;
  final VentaPendiente? ventaPendiente;
  final String ventaMensaje;
  final bool ventaBloqueada;
  final bool ventaConsultando;

  // --- Eventos de UI (la pantalla los consume y los limpia)
  final TransaccionOk? transaccionOk;
  final CartLine? lineaSeries;
  final MensajeArticulo? mensajeArticulo;

  // --- Recuperación (fase 4)
  final int? idRecuperacion;
  final String referenciaRecuperacion;
  final String comentariosRecuperacion;

  /// Retiro/gasto en curso (reemplaza la detección por título de la web).
  final MovimientoCaja? movimiento;

  /// POS bloqueado (F9): se exige iniciar sesión para continuar.
  final bool bloqueado;

  // --- Venta a crédito (se elige dentro del modal de cobro)
  final bool ventaCreditoActiva;
  final CreditoCliente? creditoCliente;
  final bool creditoCargando;
  final String creditoError;

  // --- Cotización cargada para revisión/cobro (fase 6)
  final CotizacionRecuperada? cotizacionPos;
  final List<String> cotizacionConflictos;
  final bool cotizacionCargando;

  /// Modo seguridad (fase 7): las acciones no se ejecutan; clic derecho edita sus niveles.
  final bool modoSeguridad;

  bool get esMovimiento => movimiento != null;

  bool get loteCobrarBloqueado => loteId == 0;
  double get subtotal => PosCalculator.subtotal(lineas);
  double get impuesto => PosCalculator.impuesto(lineas);
  double get total => PosCalculator.total(lineas);
  double get ahorro => PosCalculator.ahorro(lineas, modoDevolucion: modoDevolucion);

  PosState copyWith({
    PosArranque? arranque,
    String? mensajeBloqueo,
    TerminalPos? terminal,
    int? loteId,
    String? loteMensaje,
    String? tienda,
    bool? impuestoIncluidoEnPrecio,
    Map<int, ImpuestoPos>? impuestos,
    List<CartLine>? lineas,
    bool? modoDevolucion,
    String? tituloHeader,
    Object? cliente = _sin,
    List<FormaPagoPos>? formasPago,
    bool? cargandoFormasPago,
    bool? guardandoVenta,
    Object? ventaPendiente = _sin,
    String? ventaMensaje,
    bool? ventaBloqueada,
    bool? ventaConsultando,
    Object? transaccionOk = _sin,
    Object? lineaSeries = _sin,
    Object? mensajeArticulo = _sin,
    Object? idRecuperacion = _sin,
    String? referenciaRecuperacion,
    String? comentariosRecuperacion,
    Object? movimiento = _sin,
    bool? bloqueado,
    bool? ventaCreditoActiva,
    Object? creditoCliente = _sin,
    bool? creditoCargando,
    String? creditoError,
    Object? cotizacionPos = _sin,
    List<String>? cotizacionConflictos,
    bool? cotizacionCargando,
    bool? modoSeguridad,
  }) =>
      PosState(
        arranque: arranque ?? this.arranque,
        mensajeBloqueo: mensajeBloqueo ?? this.mensajeBloqueo,
        terminal: terminal ?? this.terminal,
        loteId: loteId ?? this.loteId,
        loteMensaje: loteMensaje ?? this.loteMensaje,
        tienda: tienda ?? this.tienda,
        impuestoIncluidoEnPrecio: impuestoIncluidoEnPrecio ?? this.impuestoIncluidoEnPrecio,
        impuestos: impuestos ?? this.impuestos,
        lineas: lineas ?? this.lineas,
        modoDevolucion: modoDevolucion ?? this.modoDevolucion,
        tituloHeader: tituloHeader ?? this.tituloHeader,
        cliente: identical(cliente, _sin) ? this.cliente : cliente as Cliente?,
        formasPago: formasPago ?? this.formasPago,
        cargandoFormasPago: cargandoFormasPago ?? this.cargandoFormasPago,
        guardandoVenta: guardandoVenta ?? this.guardandoVenta,
        ventaPendiente: identical(ventaPendiente, _sin) ? this.ventaPendiente : ventaPendiente as VentaPendiente?,
        ventaMensaje: ventaMensaje ?? this.ventaMensaje,
        ventaBloqueada: ventaBloqueada ?? this.ventaBloqueada,
        ventaConsultando: ventaConsultando ?? this.ventaConsultando,
        transaccionOk: identical(transaccionOk, _sin) ? this.transaccionOk : transaccionOk as TransaccionOk?,
        lineaSeries: identical(lineaSeries, _sin) ? this.lineaSeries : lineaSeries as CartLine?,
        mensajeArticulo: identical(mensajeArticulo, _sin) ? this.mensajeArticulo : mensajeArticulo as MensajeArticulo?,
        idRecuperacion: identical(idRecuperacion, _sin) ? this.idRecuperacion : idRecuperacion as int?,
        referenciaRecuperacion: referenciaRecuperacion ?? this.referenciaRecuperacion,
        comentariosRecuperacion: comentariosRecuperacion ?? this.comentariosRecuperacion,
        movimiento: identical(movimiento, _sin) ? this.movimiento : movimiento as MovimientoCaja?,
        bloqueado: bloqueado ?? this.bloqueado,
        ventaCreditoActiva: ventaCreditoActiva ?? this.ventaCreditoActiva,
        creditoCliente: identical(creditoCliente, _sin) ? this.creditoCliente : creditoCliente as CreditoCliente?,
        creditoCargando: creditoCargando ?? this.creditoCargando,
        creditoError: creditoError ?? this.creditoError,
        cotizacionPos: identical(cotizacionPos, _sin) ? this.cotizacionPos : cotizacionPos as CotizacionRecuperada?,
        cotizacionConflictos: cotizacionConflictos ?? this.cotizacionConflictos,
        cotizacionCargando: cotizacionCargando ?? this.cotizacionCargando,
        modoSeguridad: modoSeguridad ?? this.modoSeguridad,
      );
}
