double _d(dynamic v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;
double? _dn(dynamic v) => v == null ? null : _d(v);
int _i(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;

/// `TerminalPosDto`.
class TerminalPos {
  const TerminalPos({
    required this.id,
    this.impresora1Nombre = '',
    this.impresora1Opciones = 0,
    this.impresora1Driver = true,
    this.impresora2Nombre = '',
    this.impresora2Opciones = 0,
    this.impresora2Driver = true,
  });

  final int id;
  final String impresora1Nombre;

  /// 0 = no imprimir (manual), 1 = imprimir, 2 = preguntar.
  final int impresora1Opciones;
  final bool impresora1Driver;
  final String impresora2Nombre;
  final int impresora2Opciones;
  final bool impresora2Driver;

  factory TerminalPos.fromJson(Map<String, dynamic> j) => TerminalPos(
    id: _i(j['id']),
    impresora1Nombre: (j['impresora1Nombre'] as String?) ?? '',
    impresora1Opciones: _i(j['impresora1Opciones']),
    impresora1Driver: j['impresora1Driver'] != false,
    impresora2Nombre: (j['impresora2Nombre'] as String?) ?? '',
    impresora2Opciones: _i(j['impresora2Opciones']),
    impresora2Driver: j['impresora2Driver'] != false,
  );
}

/// Subconjunto de `ConfiguracionDto` que usa el POS.
class ConfiguracionPos {
  const ConfiguracionPos({
    this.tienda = '',
    this.impuestoIncluidoEnPrecio = false,
    this.formaPagoIdPorDefecto,
    this.formaPagoIdCambioPorDefecto,
    this.venderSinInventario = false,
    this.municipio = '',
  });

  final String municipio;
  final String tienda;
  final bool impuestoIncluidoEnPrecio;
  final int? formaPagoIdPorDefecto;
  final int? formaPagoIdCambioPorDefecto;
  final bool venderSinInventario;

  factory ConfiguracionPos.fromJson(Map<String, dynamic> j) => ConfiguracionPos(
    tienda: ((j['tienda'] as String?) ?? '').trim(),
    impuestoIncluidoEnPrecio: j['impuestoIncluidoEnPrecio'] == true,
    // Ojo: el backend lo expone como `formaPagoIdporDefecto` (p minúscula).
    formaPagoIdPorDefecto: (j['formaPagoIdporDefecto'] as num?)?.toInt(),
    formaPagoIdCambioPorDefecto: (j['formaPagoIdCambioPorDefecto'] as num?)
        ?.toInt(),
    venderSinInventario: j['venderSinInventario'] == true,
    municipio: ((j['municipio'] as String?) ?? '').trim(),
  );
}

class ImpuestoPos {
  const ImpuestoPos({
    required this.id,
    required this.porcentaje,
    this.descripcion = '',
  });
  final int id;
  final double porcentaje;
  final String descripcion;

  factory ImpuestoPos.fromJson(Map<String, dynamic> j) => ImpuestoPos(
    id: _i(j['id']),
    porcentaje: _d(j['porcentaje']),
    descripcion: (j['descripcion'] as String?) ?? '',
  );
}

/// `ArticuloPosDto`.
class ArticuloPos {
  const ArticuloPos({
    required this.id,
    required this.codigo,
    required this.descripcion,
    required this.precio,
    required this.cantidad,
    this.cantidadDisponible,
    this.costo,
    this.impuestoId,
    this.enOferta = false,
    this.precioOferta,
    this.precioLimiteInferior,
    this.requiereSerie = false,
    this.mensajeTitulo,
    this.mensaje,
    this.precioA,
    this.precioB,
    this.precioC,
    this.cantidadFisica,
    this.cantidadReservada,
  });

  final int id;
  final String codigo;
  final String descripcion;
  final double precio;
  final double? costo;

  /// Disponible neto de reservas (no volver a restar reservas).
  final double cantidad;
  final double? cantidadDisponible;
  final int? impuestoId;
  final bool enOferta;
  final double? precioOferta;
  final double? precioLimiteInferior;
  final bool requiereSerie;
  final String? mensajeTitulo;
  final String? mensaje;
  final double? precioA, precioB, precioC, cantidadFisica, cantidadReservada;

  double get disponible => cantidadDisponible ?? cantidad;

  factory ArticuloPos.fromJson(Map<String, dynamic> j) => ArticuloPos(
    id: _i(j['id']),
    codigo: (j['codigo'] as String?) ?? '',
    descripcion: (j['descripcion'] as String?) ?? '',
    precio: _d(j['precio']),
    costo: _dn(j['costo']),
    cantidad: _d(j['cantidad']),
    cantidadDisponible: _dn(j['cantidadDisponible']),
    impuestoId: (j['impuestoId'] as num?)?.toInt(),
    enOferta: j['enOferta'] == true,
    precioOferta: _dn(j['precioOferta']),
    precioLimiteInferior: _dn(j['precioLimiteInferior']),
    requiereSerie: j['requiereSerie'] == true,
    mensajeTitulo: j['mensajeArticuloTitulo'] as String?,
    mensaje: j['mensajeArticuloMensaje'] as String?,
    precioA: _dn(j['precioA']),
    precioB: _dn(j['precioB']),
    precioC: _dn(j['precioC']),
    cantidadFisica: _dn(j['cantidadFisica']),
    cantidadReservada: _dn(j['cantidadReservada']),
  );
}

/// Cliente de la búsqueda del POS.
class Cliente {
  const Cliente({
    required this.id,
    required this.numeroCuenta,
    this.nombres = '',
    this.apellidos = '',
  });
  final int id;
  final String numeroCuenta;
  final String nombres;
  final String apellidos;

  String get nombreCompleto => '$nombres $apellidos'.trim();

  factory Cliente.fromJson(Map<String, dynamic> j) => Cliente(
    id: _i(j['id']),
    numeroCuenta: (j['numeroCuenta'] as String?) ?? '',
    nombres: (j['nombres'] as String?) ?? '',
    apellidos: (j['apellidos'] as String?) ?? '',
  );
}

/// Fila del buscador de artículos (endpoint administrativo ObtenerArticulos).
class ArticuloLista {
  const ArticuloLista({
    required this.codigo,
    required this.descripcion,
    required this.cantidad,
    required this.precio,
  });
  final String codigo, descripcion;
  final double cantidad, precio;

  factory ArticuloLista.fromJson(Map<String, dynamic> j) => ArticuloLista(
    codigo: (j['codigo'] as String?) ?? '',
    descripcion: (j['descripcion'] as String?) ?? '',
    cantidad: _d(j['cantidad']),
    precio: _d(j['precio']),
  );
}

/// Página genérica (`totalItems`, `items`, `totalPages`, `currentPage`).
class Pagina<T> {
  const Pagina({
    required this.items,
    this.totalItems = 0,
    this.totalPages = 1,
    this.currentPage = 1,
  });
  final List<T> items;
  final int totalItems, totalPages, currentPage;
}

/// `FormaPagoPosDto` con el importe capturado en el cobro.
class FormaPagoPos {
  FormaPagoPos({
    required this.id,
    required this.descripcion,
    this.esCredito = false,
    this.total = 0,
  });
  final int id;
  final String descripcion;
  final bool esCredito;
  double total;

  factory FormaPagoPos.fromJson(Map<String, dynamic> j) => FormaPagoPos(
    id: _i(j['id']),
    descripcion: (j['descripcion'] as String?) ?? '',
    esCredito: j['esCredito'] == true,
  );
}

/// Unidad serializada (`ArticuloSerieDisponible`).
class SerieDisponible {
  SerieDisponible({
    required this.articuloSerieId,
    required this.numeroSerie,
    this.invalidada = false,
  });
  final int articuloSerieId;
  final String numeroSerie;

  /// Marca local tras consultar disponibilidad; no reemplaza la validación del servidor.
  bool invalidada;

  factory SerieDisponible.fromJson(Map<String, dynamic> j) => SerieDisponible(
    articuloSerieId: _i(j['articuloSerieId']),
    numeroSerie: (j['numeroSerie'] as String?) ?? '',
  );
}

/// Serie/garantía de una venta confirmada (`SerieVentaFactura`).
class SerieVentaFactura {
  const SerieVentaFactura({
    required this.transaccionDetalleId,
    required this.numeroSerie,
    this.garantiaMeses,
    this.garantiaCondiciones,
    this.fechaInicioGarantia,
    this.fechaVencimientoGarantia,
  });
  final int transaccionDetalleId;
  final String numeroSerie;
  final int? garantiaMeses;
  final String? garantiaCondiciones,
      fechaInicioGarantia,
      fechaVencimientoGarantia;

  factory SerieVentaFactura.fromJson(Map<String, dynamic> j) =>
      SerieVentaFactura(
        transaccionDetalleId: _i(j['transaccionDetalleId']),
        numeroSerie: (j['numeroSerie'] as String?) ?? '',
        garantiaMeses: (j['garantiaMeses'] as num?)?.toInt(),
        garantiaCondiciones: j['garantiaCondiciones'] as String?,
        fechaInicioGarantia: j['fechaInicioGarantia'] as String?,
        fechaVencimientoGarantia: j['fechaVencimientoGarantia'] as String?,
      );
}

/// Respuesta de GuardarVenta: id de la transacción confirmada.
class VentaRespuesta {
  const VentaRespuesta({
    required this.success,
    this.message,
    this.transaccionId = 0,
    this.codigos = const [],
  });
  final bool success;
  final String? message;
  final int transaccionId;
  final List<String> codigos;
}

/// Totales de apertura y cierre del lote.
class LoteTotales {
  const LoteTotales({this.totalApertura = 0, this.totalCierre = 0});
  final double totalApertura, totalCierre;

  factory LoteTotales.fromJson(Map<String, dynamic> j) => LoteTotales(
    totalApertura: _d(j['totalApertura']),
    totalCierre: _d(j['totalCierre']),
  );
}

/// Motivo de movimiento de caja (`FlujoCajaTipo`).
class FlujoCajaTipo {
  const FlujoCajaTipo({
    required this.id,
    this.descripcion = '',
    this.tipoDescripcion = '',
  });
  final int id;
  final String descripcion, tipoDescripcion;

  factory FlujoCajaTipo.fromJson(Map<String, dynamic> j) => FlujoCajaTipo(
    id: _i(j['id']),
    descripcion: (j['descripcion'] as String?) ?? '',
    tipoDescripcion: (j['tipoDescripcion'] as String?) ?? '',
  );
}

/// Borrador de un movimiento de caja (retiro = 1, gasto = 2) -> `GuardarDesembolso`.
class MovimientoCaja {
  const MovimientoCaja({
    required this.tipo,
    this.monto = 0,
    this.comentario = '',
    this.beneficiario = '',
    this.flujoCajaTipoId = 0,
    this.motivoDescripcion = '',
    this.formaPago = '',
  });

  /// 1 = retiro de efectivo, 2 = gasto.
  final int tipo;
  final double monto;
  final String comentario, beneficiario, motivoDescripcion, formaPago;
  final int flujoCajaTipoId;

  bool get esGasto => tipo == 2;
  String get titulo => esGasto ? 'Gasto' : 'Retirar Efectivo';

  MovimientoCaja copyWith({
    double? monto,
    String? comentario,
    String? beneficiario,
    int? flujoCajaTipoId,
    String? motivoDescripcion,
    String? formaPago,
  }) => MovimientoCaja(
    tipo: tipo,
    monto: monto ?? this.monto,
    comentario: comentario ?? this.comentario,
    beneficiario: beneficiario ?? this.beneficiario,
    flujoCajaTipoId: flujoCajaTipoId ?? this.flujoCajaTipoId,
    motivoDescripcion: motivoDescripcion ?? this.motivoDescripcion,
    formaPago: formaPago ?? this.formaPago,
  );

  Map<String, dynamic> toRequest(int loteId, int usuarioId) => {
    'tipo': tipo,
    'loteId': loteId,
    'monto': monto,
    'formaPago': formaPago,
    'comentario': comentario,
    'beneficiario': beneficiario,
    'flujoCajaTipoId': flujoCajaTipoId,
    'motivoDescripcion': motivoDescripcion,
    'usuarioId': usuarioId,
  };
}

/// Recibo del diario (`DiarioTicketDto`).
class DiarioTicket {
  const DiarioTicket({
    required this.diarioId,
    this.usuario = '',
    this.nombreCliente,
    this.loteId = 0,
    this.terminalNumero = 0,
    this.tipoTransaccion = 0,
    this.referenciaId = 0,
    this.fechaTransaccion,
    this.ticketHtml = '',
  });
  final int diarioId, loteId, terminalNumero, tipoTransaccion, referenciaId;
  final String usuario, ticketHtml;
  final String? nombreCliente, fechaTransaccion;

  factory DiarioTicket.fromJson(Map<String, dynamic> j) => DiarioTicket(
    diarioId: _i(j['diarioId']),
    usuario: (j['usuario'] as String?) ?? '',
    nombreCliente: j['nombreCliente'] as String?,
    loteId: _i(j['loteId']),
    terminalNumero: _i(j['terminalNumero']),
    tipoTransaccion: _i(j['tipoTransaccion']),
    referenciaId: _i(j['referenciaId']),
    fechaTransaccion: j['fechaTransaccion'] as String?,
    ticketHtml: ((j['ticketHtml'] as String?) ?? '')
        .replaceFirst(
          RegExp(r'^\s*<\?xml[^>]*\?>\s*', caseSensitive: false),
          '',
        )
        .trim(),
  );
}

/// Fila del buscador de diarios (`DiarioElectronicoDto`).
class DiarioFila {
  const DiarioFila({
    required this.diario,
    this.terminal = 0,
    this.loteId = 0,
    this.transaccion = 0,
    this.referenciaId = 0,
    this.cliente = '',
    this.fecha,
  });
  final int diario, terminal, loteId, transaccion, referenciaId;
  final String cliente;
  final String? fecha;

  factory DiarioFila.fromJson(Map<String, dynamic> j) => DiarioFila(
    diario: _i(j['diario']),
    terminal: _i(j['terminal']),
    loteId: _i(j['loteId']),
    transaccion: _i(j['transaccion']),
    referenciaId: _i(j['referenciaId']),
    cliente: (j['cliente'] as String?) ?? '',
    fecha: j['fecha'] as String?,
  );
}

/// Nombre del tipo de transacción del diario.
String tipoTransaccionDiario(int t) => switch (t) {
  1 => 'Ventas',
  2 => 'Retiro',
  3 => 'Gasto',
  4 => 'Reporte Z',
  5 => 'Abono a crédito',
  6 => 'Anulación de abono',
  7 => 'Devolución de venta a crédito',
  _ => '',
};

// ---------------------------------------------------------------------------
// Fase 4: facturas en espera y recuperación de transacciones
// ---------------------------------------------------------------------------

/// Fila del listado de facturas en espera.
class FacturaEsperaItem {
  const FacturaEsperaItem({
    required this.id,
    this.referencia = '',
    this.clienteId,
    this.nombreCliente,
    this.usuarioNombre,
    this.terminalId,
    this.total = 0,
    this.cantidadLineas = 0,
    this.fechaUtc = '',
  });
  final int id;
  final String referencia, fechaUtc;
  final int? clienteId, terminalId;
  final String? nombreCliente, usuarioNombre;
  final double total;
  final int cantidadLineas;

  factory FacturaEsperaItem.fromJson(Map<String, dynamic> j) =>
      FacturaEsperaItem(
        id: _i(j['id']),
        referencia: (j['referencia'] as String?) ?? '',
        clienteId: (j['clienteId'] as num?)?.toInt(),
        nombreCliente: j['nombreCliente'] as String?,
        usuarioNombre: j['usuarioNombre'] as String?,
        terminalId: (j['terminalId'] as num?)?.toInt(),
        total: _d(j['total']),
        cantidadLineas: _i(j['cantidadLineas']),
        fechaUtc: (j['fechaUtc'] as String?) ?? '',
      );
}

/// Factura en espera ya consumida en el servidor (el registro deja de existir allí).
class FacturaEsperaRecuperada {
  const FacturaEsperaRecuperada({
    required this.id,
    this.referencia = '',
    this.clienteId,
    this.nombreCliente,
    this.payload = '',
  });
  final int id;
  final String referencia, payload;
  final int? clienteId;
  final String? nombreCliente;

  factory FacturaEsperaRecuperada.fromJson(Map<String, dynamic> j) =>
      FacturaEsperaRecuperada(
        id: _i(j['id']),
        referencia: (j['referencia'] as String?) ?? '',
        clienteId: (j['clienteId'] as num?)?.toInt(),
        nombreCliente: j['nombreCliente'] as String?,
        payload: (j['payload'] as String?) ?? '',
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'referencia': referencia,
    'clienteId': clienteId,
    'nombreCliente': nombreCliente,
    'payload': payload,
  };
}

/// Fila del buscador de transacciones a recuperar para devolución.
class TransaccionListItem {
  const TransaccionListItem({
    required this.id,
    this.total = 0,
    this.referencia = '',
    this.clienteNombre = '',
    this.usuarioNombre = '',
    this.fechaTransaccion,
  });
  final int id;
  final double total;
  final String referencia, clienteNombre, usuarioNombre;
  final String? fechaTransaccion;

  factory TransaccionListItem.fromJson(Map<String, dynamic> j) =>
      TransaccionListItem(
        id: _i(j['id']),
        total: _d(j['total']),
        referencia: (j['referencia'] as String?) ?? '',
        clienteNombre: (j['clienteNombre'] as String?) ?? '',
        usuarioNombre: (j['usuarioNombre'] as String?) ?? '',
        fechaTransaccion: j['fechaTransaccion'] as String?,
      );
}

class TransaccionDetalleRecuperada {
  const TransaccionDetalleRecuperada({
    required this.articuloId,
    this.codigo = '',
    this.descripcion = '',
    this.precio = 0,
    this.precioCompleto = 0,
    this.costo = 0,
    this.cantidad = 0,
    this.comision = 0,
    this.impuestoId = 0,
    this.vendedorId,
    this.requiereSerie,
  });
  final int articuloId, impuestoId;
  final String codigo, descripcion;
  final double precio, precioCompleto, costo, cantidad, comision;
  final int? vendedorId;

  /// null = el backend no lo informó (hay que consultarlo).
  final bool? requiereSerie;

  factory TransaccionDetalleRecuperada.fromJson(Map<String, dynamic> j) =>
      TransaccionDetalleRecuperada(
        articuloId: _i(j['articuloId']),
        codigo: (j['codigo'] as String?) ?? '',
        descripcion: (j['descripcion'] as String?) ?? '',
        precio: _d(j['precio']),
        precioCompleto: _d(j['precioCompleto']),
        costo: _d(j['costo']),
        cantidad: _d(j['cantidad']),
        comision: _d(j['comision']),
        impuestoId: _i(j['impuestoId']),
        vendedorId: (j['vendedorId'] as num?)?.toInt(),
        requiereSerie: j['requiereSerie'] as bool?,
      );
}

class TransaccionRecuperada {
  const TransaccionRecuperada({
    this.id,
    this.comentarios = '',
    this.clienteId,
    this.nombreCliente = '',
    this.loteId = 0,
    this.detalles = const [],
  });
  final int? id;
  final String comentarios, nombreCliente;
  final int? clienteId;
  final int loteId;
  final List<TransaccionDetalleRecuperada> detalles;

  factory TransaccionRecuperada.fromJson(Map<String, dynamic> j) {
    final h = Map<String, dynamic>.from((j['transaccion'] as Map?) ?? const {});
    return TransaccionRecuperada(
      id: (h['id'] as num?)?.toInt(),
      comentarios: (h['comentarios'] as String?) ?? '',
      clienteId: (h['clienteId'] as num?)?.toInt(),
      nombreCliente: ((h['nombreCliente'] as String?) ?? '').trim(),
      loteId: _i(h['loteId']),
      detalles: ((j['transaccionDetalle'] as List?) ?? const [])
          .map(
            (e) => TransaccionDetalleRecuperada.fromJson(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList(),
    );
  }
}

// ---------------------------------------------------------------------------
// Fase 5: crédito
// ---------------------------------------------------------------------------

class CreditoCliente {
  const CreditoCliente({
    required this.clienteId,
    this.creditoHabilitado = false,
    this.limiteCredito = 0,
    this.diasCredito = 0,
    this.balanceCredito = 0,
    this.disponible = 0,
    this.ventasCreditoDisponibles,
    this.cobrosCreditoDisponibles,
    this.operacionesCreditoDisponibles = true,
  });
  final int clienteId, diasCredito;
  final bool creditoHabilitado, operacionesCreditoDisponibles;
  final double limiteCredito, balanceCredito, disponible;

  /// null = el backend no lo informa (se considera disponible).
  final bool? ventasCreditoDisponibles, cobrosCreditoDisponibles;

  factory CreditoCliente.fromJson(Map<String, dynamic> j) => CreditoCliente(
    clienteId: _i(j['clienteId']),
    creditoHabilitado: j['creditoHabilitado'] == true,
    limiteCredito: _d(j['limiteCredito']),
    diasCredito: _i(j['diasCredito']),
    balanceCredito: _d(j['balanceCredito']),
    disponible: _d(j['disponible']),
    ventasCreditoDisponibles: j['ventasCreditoDisponibles'] as bool?,
    cobrosCreditoDisponibles: j['cobrosCreditoDisponibles'] as bool?,
    operacionesCreditoDisponibles: j['operacionesCreditoDisponibles'] != false,
  );
}
