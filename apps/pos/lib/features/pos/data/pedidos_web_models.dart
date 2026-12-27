import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

double _d(dynamic v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;
int _i(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;
String _s(dynamic v) => v == null ? '' : '$v';
String? _sN(dynamic v) => v == null ? null : '$v';

/// `EstadoOrdenOnline` (valores numéricos del backend).
abstract final class EstadoPedido {
  static const pendiente = 0;
  static const preparando = 1;
  static const listaParaRecoger = 2;
  static const entregada = 3;
  static const cancelada = 4;
  static const expirada = 5;

  static String texto(int? e) => switch (e) {
    pendiente => 'Pendiente',
    preparando => 'Preparando',
    listaParaRecoger => 'Lista para recoger',
    entregada => 'Entregada',
    cancelada => 'Cancelada',
    expirada => 'Expirada',
    _ => 'Desconocido',
  };

  /// Colores de los badges de Bootstrap: (fondo, texto).
  static (Color, Color) colores(int e) => switch (e) {
    pendiente => (const Color(0xFFFDF3DC), const Color(0xFF9A6700)),
    preparando => (const Color(0xFF0DCAF0), Colors.black),
    listaParaRecoger => (const Color(0xFF1F4E8C), Colors.white),
    entregada => (const Color(0xFF198754), Colors.white),
    cancelada => (const Color(0xFFB42318), Colors.white),
    expirada => (const Color(0xFF667286), Colors.white),
    _ => (const Color(0xFFF8FAFC), Colors.black),
  };

  /// Transiciones permitidas (idénticas al POS web).
  static List<int> permitidos(int e) => switch (e) {
    pendiente => [preparando, cancelada, expirada],
    preparando => [listaParaRecoger, cancelada],
    listaParaRecoger => [entregada, cancelada],
    _ => const [],
  };
}

abstract final class FormaPagoPedido {
  static const efectivo = 1;
  static const transferencia = 2;
  static const payPal = 3;
  static const visa = 4;

  static String texto(int? f) => switch (f) {
    efectivo => 'Efectivo',
    transferencia => 'Transferencia',
    payPal => 'PayPal',
    visa => 'Visa',
    _ => 'Desconocido',
  };
}

abstract final class MetodoEntregaPedido {
  static const recogerEnTienda = 1;
  static const entregaADomicilio = 2;

  static String texto(int? m) => switch (m) {
    recogerEnTienda => 'Recoger en tienda',
    entregaADomicilio => 'Entrega a domicilio',
    _ => 'Desconocido',
  };
}

/// Fecha local `dd/MM/yyyy HH:mm` del pedido (el backend envía UTC).
String fechaPedido(String? iso) {
  if (iso == null || iso.trim().isEmpty) return '---';
  final t = iso.trim();
  final tieneZona = t.endsWith('Z') || RegExp(r'[+-]\d{2}:?\d{2}$').hasMatch(t);
  final d = DateTime.tryParse(tieneZona ? t : '${t}Z');
  if (d == null) return iso;
  return DateFormat('dd/MM/yyyy HH:mm').format(d.toLocal());
}

class PedidoResumen {
  const PedidoResumen({
    required this.id,
    this.numeroOrden = '',
    this.nombreCliente = '',
    this.telefono = '',
    this.total = 0,
    this.estado = 0,
    this.formaPago = 0,
    this.metodoEntrega = 0,
    this.fechaCreacion = '',
  });
  final int id, estado, formaPago, metodoEntrega;
  final String numeroOrden, nombreCliente, telefono, fechaCreacion;
  final double total;

  factory PedidoResumen.fromJson(Map<String, dynamic> j) => PedidoResumen(
    id: _i(j['id']),
    numeroOrden: _s(j['numeroOrden']),
    nombreCliente: _s(j['nombreCliente']),
    telefono: _s(j['telefono']),
    total: _d(j['total']),
    estado: _i(j['estado']),
    formaPago: _i(j['formaPago']),
    metodoEntrega: _i(j['metodoEntrega']),
    fechaCreacion: _s(j['fechaCreacion']),
  );
}

class PaginaPedidos {
  const PaginaPedidos({this.items = const [], this.totalRecords = 0});
  final List<PedidoResumen> items;
  final int totalRecords;

  factory PaginaPedidos.fromJson(Map<String, dynamic> j) => PaginaPedidos(
    items: ((j['items'] as List?) ?? const [])
        .map((e) => PedidoResumen.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    totalRecords: _i(j['totalRecords']),
  );
}

class PedidoDireccion {
  const PedidoDireccion({
    this.nombreContacto,
    this.telefono,
    this.departamento,
    this.municipio,
    this.direccion,
    this.referencia,
  });
  final String? nombreContacto,
      telefono,
      departamento,
      municipio,
      direccion,
      referencia;

  factory PedidoDireccion.fromJson(Map<String, dynamic> j) => PedidoDireccion(
    nombreContacto: _sN(j['nombreContacto']),
    telefono: _sN(j['telefono']),
    departamento: _sN(j['departamento']),
    municipio: _sN(j['municipio']),
    direccion: _sN(j['direccion']),
    referencia: _sN(j['referencia']),
  );
}

class PedidoItem {
  const PedidoItem({
    required this.ordenOnlineDetalleId,
    required this.articuloId,
    this.descripcionArticulo = '',
    this.cantidad = 0,
    this.precio = 0,
    this.impuesto = 0,
    this.total = 0,
    this.requiereSerie,
  });
  final int ordenOnlineDetalleId, articuloId;
  final String descripcionArticulo;
  final double cantidad, precio, impuesto, total;

  /// null = el backend no lo informa (se consulta el seguimiento de series del artículo).
  final bool? requiereSerie;

  factory PedidoItem.fromJson(Map<String, dynamic> j) => PedidoItem(
    ordenOnlineDetalleId: _i(j['ordenOnlineDetalleId']),
    articuloId: _i(j['articuloId']),
    descripcionArticulo: _s(j['descripcionArticulo']),
    cantidad: _d(j['cantidad']),
    precio: _d(j['precio']),
    impuesto: _d(j['impuesto']),
    total: _d(j['total']),
    requiereSerie: j['requiereSerie'] is bool
        ? j['requiereSerie'] as bool
        : null,
  );
}

class PedidoPago {
  const PedidoPago({
    this.proveedor = '',
    this.monto = 0,
    this.estado = '',
    this.fecha = '',
  });
  final String proveedor, estado, fecha;
  final double monto;

  factory PedidoPago.fromJson(Map<String, dynamic> j) => PedidoPago(
    proveedor: _s(j['proveedor']),
    monto: _d(j['monto']),
    estado: _s(j['estado']),
    fecha: _s(j['fecha']),
  );
}

class PedidoDetalle {
  const PedidoDetalle({
    required this.id,
    this.numeroOrden = '',
    this.estado = 0,
    this.subTotal = 0,
    this.impuesto = 0,
    this.costoEnvio = 0,
    this.total = 0,
    this.nombreCliente = '',
    this.email,
    this.telefono = '',
    this.formaPago = 0,
    this.metodoEntrega = 0,
    this.fechaCreacion = '',
    this.fechaExpiracion,
    this.comentarios,
    this.comprobanteUrl,
    this.direccion,
    this.detalles = const [],
    this.pagos = const [],
    this.puedeCambiarEstado,
  });
  final int id, estado, formaPago, metodoEntrega;
  final String numeroOrden, nombreCliente, telefono, fechaCreacion;
  final double subTotal, impuesto, costoEnvio, total;
  final String? email, fechaExpiracion, comentarios, comprobanteUrl;
  final PedidoDireccion? direccion;
  final List<PedidoItem> detalles;
  final List<PedidoPago> pagos;
  final bool? puedeCambiarEstado;

  /// `puedeCambiarEstadoDetalle`: lo que informe el backend, o las transiciones locales.
  bool get cambiaEstado =>
      puedeCambiarEstado ?? EstadoPedido.permitidos(estado).isNotEmpty;

  PedidoDetalle conEstado(int e) => PedidoDetalle(
    id: id,
    numeroOrden: numeroOrden,
    estado: e,
    subTotal: subTotal,
    impuesto: impuesto,
    costoEnvio: costoEnvio,
    total: total,
    nombreCliente: nombreCliente,
    email: email,
    telefono: telefono,
    formaPago: formaPago,
    metodoEntrega: metodoEntrega,
    fechaCreacion: fechaCreacion,
    fechaExpiracion: fechaExpiracion,
    comentarios: comentarios,
    comprobanteUrl: comprobanteUrl,
    direccion: direccion,
    detalles: detalles,
    pagos: pagos,
    puedeCambiarEstado: puedeCambiarEstado,
  );

  factory PedidoDetalle.fromJson(Map<String, dynamic> j) => PedidoDetalle(
    id: _i(j['id']),
    numeroOrden: _s(j['numeroOrden']),
    estado: _i(j['estado']),
    subTotal: _d(j['subTotal']),
    impuesto: _d(j['impuesto']),
    costoEnvio: _d(j['costoEnvio']),
    total: _d(j['total']),
    nombreCliente: _s(j['nombreCliente']),
    email: _sN(j['email']),
    telefono: _s(j['telefono']),
    formaPago: _i(j['formaPago']),
    metodoEntrega: _i(j['metodoEntrega']),
    fechaCreacion: _s(j['fechaCreacion']),
    fechaExpiracion: _sN(j['fechaExpiracion']),
    comentarios: _sN(j['comentarios']),
    comprobanteUrl: _sN(j['comprobanteUrl']),
    direccion: j['direccion'] is Map
        ? PedidoDireccion.fromJson(
            Map<String, dynamic>.from(j['direccion'] as Map),
          )
        : null,
    detalles: ((j['detalles'] as List?) ?? const [])
        .map((e) => PedidoItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    pagos: ((j['pagos'] as List?) ?? const [])
        .map((e) => PedidoPago.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    puedeCambiarEstado: j['puedeCambiarEstado'] is bool
        ? j['puedeCambiarEstado'] as bool
        : null,
  );
}

class VentaPedidoResultado {
  const VentaPedidoResultado({this.transaccionId = 0, this.numeroOrden = ''});
  final int transaccionId;
  final String numeroOrden;

  factory VentaPedidoResultado.fromJson(Map<String, dynamic> j) =>
      VentaPedidoResultado(
        transaccionId: _i(j['transaccionId']),
        numeroOrden: _s(j['numeroOrden']),
      );
}
