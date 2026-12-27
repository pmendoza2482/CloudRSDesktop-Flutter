import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/utils/money.dart';
import '../data/pedidos_web_models.dart';
import '../data/pos_models.dart';
import '../data/pos_repository.dart';

/// Resultado de `verificarDetallesRequierenSerie`.
enum EstadoSeriesPedido { ordinaria, serializada, indeterminada }

/// Línea serializada de un pedido web pendiente de captura de series (`PedidoWebSerieLinea`).
class LineaSeriesPedido {
  LineaSeriesPedido({
    required this.detalleId,
    required this.articuloId,
    required this.descripcion,
    required this.cantidad,
  }) : cantidadValida = cantidad > 0 && cantidad == cantidad.truncateToDouble();

  factory LineaSeriesPedido.desde(PedidoItem d) => LineaSeriesPedido(
        detalleId: d.ordenOnlineDetalleId,
        articuloId: d.articuloId,
        descripcion: d.descripcionArticulo.isEmpty ? 'Artículo ${d.articuloId}' : d.descripcionArticulo,
        cantidad: d.cantidad,
      );

  final int detalleId, articuloId;
  final String descripcion;
  final double cantidad;
  final bool cantidadValida;
  List<SerieDisponible> series = [];
  String error = '';
  bool mostrarDisponibles = false;
  bool cargandoDisponibles = false;
  String errorDisponibles = '';
  int page = 1, totalPages = 1;
  List<SerieDisponible> disponibles = const [];

  int get cantidadEntera => cantidad.toInt();
}

/// Resultado de procesar la venta de un pedido: qué debe hacer la UI a continuación.
class ResultadoVentaPedido {
  const ResultadoVentaPedido({
    required this.exito,
    required this.mensaje,
    this.transaccionId = 0,
    this.cerrar = false,
    this.reabrirSeries = false,
    this.refrescarDetalle = false,
  });
  final bool exito;
  final String mensaje;
  final int transaccionId;

  /// El pedido ya no admite venta: cerrar detalle y refrescar el listado.
  final bool cerrar;
  final bool reabrirSeries;

  /// Resultado incierto (Visa): consultar el estado real del pedido.
  final bool refrescarDetalle;
}

/// Reglas de negocio de Pedidos Web (portadas de `pos.component.ts`), sin UI.
class PedidosWebLogic {
  PedidosWebLogic(this._repo);
  final PosRepository _repo;

  /// `verificarDetallesRequierenSerie`.
  Future<EstadoSeriesPedido> verificarSeries(List<PedidoItem> detalles) async {
    if (detalles.any((d) => d.requiereSerie == true)) return EstadoSeriesPedido.serializada;
    final ids = {
      for (final d in detalles.where((d) => d.requiereSerie != false && d.articuloId > 0)) d.articuloId
    };
    if (ids.isEmpty) return EstadoSeriesPedido.ordinaria;
    final res = await Future.wait(ids.map(_repo.requiereSerie));
    if (res.any((r) => r == null)) return EstadoSeriesPedido.indeterminada;
    return res.any((r) => r == true) ? EstadoSeriesPedido.serializada : EstadoSeriesPedido.ordinaria;
  }

  /// Líneas que requieren serie (`prepararLineasSeriesPedidoWeb`). null = no se pudo verificar.
  Future<List<LineaSeriesPedido>?> lineasSerializadas(List<PedidoItem> detalles) async {
    final items = detalles.where((d) => d.articuloId > 0).toList();
    final sinIndicador = {for (final d in items.where((d) => d.requiereSerie == null)) d.articuloId};
    final seguimiento = <int, bool>{};
    if (sinIndicador.isNotEmpty) {
      final ids = sinIndicador.toList();
      final res = await Future.wait(ids.map(_repo.requiereSerie));
      if (res.any((r) => r == null)) return null;
      for (var i = 0; i < ids.length; i++) {
        seguimiento[ids[i]] = res[i] == true;
      }
    }
    return [
      for (final d in items)
        if (d.requiereSerie == true || (d.requiereSerie == null && seguimiento[d.articuloId] == true))
          LineaSeriesPedido.desde(d)
    ];
  }

  /// `errorSeriesPedidoWeb`: null si la captura es válida.
  static String? errorSeries(List<LineaSeriesPedido> lineas) {
    for (final l in lineas) {
      if (!l.cantidadValida) {
        return 'El artículo "${l.descripcion}" tiene una cantidad que no es un entero positivo; no se pueden capturar series.';
      }
      if (l.detalleId <= 0) return 'El pedido no incluye el identificador del detalle de "${l.descripcion}".';
      if (l.series.any((s) => s.invalidada)) return 'Revise las unidades con serie de "${l.descripcion}".';
      if (l.series.length != l.cantidadEntera) {
        return 'Capture una serie por unidad de "${l.descripcion}" (${l.series.length} de ${l.cantidadEntera}).';
      }
    }
    final ids = [for (final l in lineas) ...l.series.map((s) => s.articuloSerieId)];
    if (ids.length > 1000) return 'La venta no puede contener más de 1000 series.';
    if (ids.toSet().length != ids.length) return 'No se puede repetir una serie entre renglones del pedido.';
    return null;
  }

  static List<Map<String, dynamic>> seriesParaEnvio(List<LineaSeriesPedido> lineas) => [
        for (final l in lineas.where((l) => l.series.isNotEmpty))
          {'ordenOnlineDetalleId': l.detalleId, 'articuloSerieIds': l.series.map((s) => s.articuloSerieId).toList()}
      ];

  /// `cobroEfectivoPedidoWebValido`.
  static bool efectivoValido(double total, double recibido) => recibido.isFinite && recibido > 0 && recibido >= total;

  static double cambioEfectivo(double total, double recibido) => round2((recibido - total) > 0 ? recibido - total : 0);

  /// `procesarVentaPedidoWeb`: ejecuta la venta e interpreta la respuesta como el POS web.
  Future<ResultadoVentaPedido> procesarVenta({
    required PedidoDetalle pedido,
    required double montoRecibido,
    required int usuarioId,
    required int loteId,
    required String login,
    List<Map<String, dynamic>>? series,
  }) async {
    final esVisa = pedido.formaPago == FormaPagoPedido.visa;
    final conSeries = series != null && series.isNotEmpty;
    final body = {
      'ordenOnlineId': pedido.id,
      'montoRecibido': round2(montoRecibido),
      'usuarioId': usuarioId,
      'loteId': loteId,
      'modificadoPor': login,
      if (conSeries) 'seriesPorDetalle': series,
    };
    try {
      final r = await _repo.procesarVentaPedidoWeb(body);
      if (!r.success) {
        final m = r.message ?? 'No fue posible procesar la venta.';
        return ResultadoVentaPedido(
          exito: false,
          mensaje: m,
          cerrar: m.toLowerCase().contains('ya fue procesada'),
          reabrirSeries: !m.toLowerCase().contains('ya fue procesada') && conSeries,
        );
      }
      final m = r.message ?? 'Venta procesada correctamente.';
      final id = r.data?.transaccionId ?? 0;
      return ResultadoVentaPedido(
        exito: true,
        mensaje: esVisa && id > 0 ? '$m Venta: $id.' : m,
        transaccionId: id,
      );
    } on ApiException catch (e) {
      final status = e.statusCode ?? 0;
      final reabrir = conSeries && [400, 404, 409].contains(status);
      if (esVisa) {
        final incierto = status == 0 || status >= 500;
        return ResultadoVentaPedido(
          exito: false,
          mensaje: incierto
              ? 'No fue posible confirmar el procesamiento de la venta. Consulte el estado del pedido antes de volver a intentarlo.'
              : (e.message.isEmpty ? 'La orden no puede procesarse en su estado actual.' : e.message),
          refrescarDetalle: incierto || status == 409,
          reabrirSeries: reabrir,
        );
      }
      return ResultadoVentaPedido(
        exito: false,
        mensaje: e.message.isEmpty ? 'No fue posible procesar la venta.' : e.message,
        reabrirSeries: reabrir,
      );
    }
  }
}
