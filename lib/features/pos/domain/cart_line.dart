import '../data/pos_models.dart';

/// Línea del carrito (`FacturaDetalle` del POS web).
class CartLine {
  CartLine({
    required this.articuloId,
    required this.codigo,
    required this.descripcion,
    required this.precio,
    required this.precioCompleto,
    required this.impuestoId,
    required this.cantidad,
    this.enOferta = false,
    this.costo = 0,
    this.existencia = 0,
    this.requiereSerie = false,
    this.precioLimiteInferior,
    this.comision = 0,
    this.vendedorId,
    this.precioA,
    this.precioB,
    this.precioC,
    this.precioOferta,
  });

  final int articuloId;
  final String codigo;
  final String descripcion;

  /// Precio unitario vigente (negativo en devoluciones).
  double precio;
  final double precioCompleto;
  bool enOferta;
  final double costo;
  final int impuestoId;

  /// Disponible conocido al agregar la línea.
  final double existencia;

  /// Disponible refrescado al consultar el artículo (si es null se usa [existencia]).
  double? existenciaActual;
  final bool requiereSerie;
  final double? precioLimiteInferior;
  final double comision;
  final int? vendedorId;
  final double? precioA, precioB, precioC, precioOferta;

  /// Negativa en devoluciones.
  double cantidad;

  double subtotalUnitario = 0;
  double impuestoUnitario = 0;
  double totalUnitario = 0;
  double subtotal = 0;
  double total = 0;

  /// Unidades serializadas seleccionadas (artículos con `requiereSerie`).
  List<SerieDisponible> series = [];

  /// Más unidades que la existencia conocida (las devoluciones no aplican).
  bool get sinExistencia => cantidad > 0 && cantidad.abs() > (existenciaActual ?? existencia);
}
