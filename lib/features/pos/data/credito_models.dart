double _d(dynamic v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;
int _i(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;

/// Factura a crédito con saldo pendiente (`CuentaPorCobrarItem`).
class CuentaPorCobrar {
  const CuentaPorCobrar({
    required this.id,
    this.transaccionId = 0,
    this.fechaVencimiento = '',
    this.importeOriginal = 0,
    this.saldoPendiente = 0,
  });
  final int id, transaccionId;
  final String fechaVencimiento;
  final double importeOriginal, saldoPendiente;

  factory CuentaPorCobrar.fromJson(Map<String, dynamic> j) => CuentaPorCobrar(
    id: _i(j['id']),
    transaccionId: _i(j['transaccionId']),
    fechaVencimiento: (j['fechaVencimiento'] as String?) ?? '',
    importeOriginal: _d(j['importeOriginal']),
    saldoPendiente: _d(j['saldoPendiente']),
  );
}

class PaginaCredito<T> {
  const PaginaCredito({
    required this.items,
    this.totalPages = 1,
    this.currentPage = 1,
  });
  final List<T> items;
  final int totalPages, currentPage;
}

class MedioPago {
  const MedioPago({
    required this.id,
    required this.descripcion,
    this.permiteCambio = false,
  });
  final int id;
  final String descripcion;
  final bool permiteCambio;

  factory MedioPago.fromJson(Map<String, dynamic> j) => MedioPago(
    id: _i(j['id']),
    descripcion: (j['descripcion'] as String?) ?? '',
    permiteCambio: j['permiteCambio'] == true,
  );
}

class CobroPrevisualizacion {
  const CobroPrevisualizacion({
    this.total = 0,
    this.balanceAnterior = 0,
    this.balancePosterior = 0,
  });
  final double total, balanceAnterior, balancePosterior;

  factory CobroPrevisualizacion.fromJson(Map<String, dynamic> j) =>
      CobroPrevisualizacion(
        total: _d(j['total']),
        balanceAnterior: _d(j['balanceAnterior']),
        balancePosterior: _d(j['balancePosterior']),
      );
}

/// Abono confirmado (`CobroCredito`).
class CobroCredito {
  const CobroCredito({
    required this.id,
    this.loteId = 0,
    this.cambio = 0,
    this.formaPagoCambio = '',
  });
  final int id, loteId;
  final double cambio;
  final String formaPagoCambio;

  factory CobroCredito.fromJson(Map<String, dynamic> j) {
    final pagos = (j['pagos'] as List?) ?? const [];
    final pagoCambio = pagos
        .whereType<Map>()
        .where((p) => _d(p['monto']) < 0)
        .firstOrNull;
    return CobroCredito(
      id: _i(j['id']),
      loteId: _i(j['loteId']),
      cambio: _d(j['cambio']),
      formaPagoCambio: ((pagoCambio?['descripcion'] as String?) ?? '').trim(),
    );
  }
}

class DevolucionSerie {
  const DevolucionSerie({
    required this.id,
    this.numeroSerie = '',
    this.disponible = false,
  });
  final int id;
  final String numeroSerie;
  final bool disponible;

  factory DevolucionSerie.fromJson(Map<String, dynamic> j) => DevolucionSerie(
    id: _i(j['id']),
    numeroSerie: (j['numeroSerie'] as String?) ?? '',
    disponible: j['disponible'] == true,
  );
}

class DevolucionLineaDisponible {
  const DevolucionLineaDisponible({
    required this.transaccionDetalleId,
    this.descripcion = '',
    this.cantidad = 0,
    this.cantidadDevuelta = 0,
    this.cantidadDisponible = 0,
    this.precio = 0,
    this.total = 0,
    this.requiereSerie = false,
    this.series = const [],
  });
  final int transaccionDetalleId;
  final String descripcion;
  final double cantidad, cantidadDevuelta, cantidadDisponible, precio, total;
  final bool requiereSerie;
  final List<DevolucionSerie> series;

  factory DevolucionLineaDisponible.fromJson(Map<String, dynamic> j) =>
      DevolucionLineaDisponible(
        transaccionDetalleId: _i(j['transaccionDetalleId']),
        descripcion: (j['descripcion'] as String?) ?? '',
        cantidad: _d(j['cantidad']),
        cantidadDevuelta: _d(j['cantidadDevuelta']),
        cantidadDisponible: _d(j['cantidadDisponible']),
        precio: _d(j['precio']),
        total: _d(j['total']),
        requiereSerie: j['requiereSerie'] == true,
        series: ((j['series'] as List?) ?? const [])
            .map(
              (e) =>
                  DevolucionSerie.fromJson(Map<String, dynamic>.from(e as Map)),
            )
            .toList(),
      );
}

class DevolucionVentaDisponible {
  const DevolucionVentaDisponible({
    required this.transaccionId,
    this.valido = true,
    this.total = 0,
    this.envio = 0,
    this.envioDevuelto = 0,
    this.saldoPendiente = 0,
    this.lineas = const [],
  });
  final int transaccionId;
  final bool valido;
  final double total, envio, envioDevuelto, saldoPendiente;
  final List<DevolucionLineaDisponible> lineas;

  double get envioDisponible =>
      ((envio - envioDevuelto).clamp(0, double.infinity)).toDouble();

  factory DevolucionVentaDisponible.fromJson(Map<String, dynamic> j) =>
      DevolucionVentaDisponible(
        transaccionId: _i(j['transaccionId']),
        valido: j['valido'] != false,
        total: _d(j['total']),
        envio: _d(j['envio']),
        envioDevuelto: _d(j['envioDevuelto']),
        saldoPendiente: _d(j['saldoPendiente']),
        lineas: ((j['lineas'] as List?) ?? const [])
            .map(
              (e) => DevolucionLineaDisponible.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList(),
      );
}

class DevolucionPrevisualizacion {
  const DevolucionPrevisualizacion({
    this.total = 0,
    this.impuesto = 0,
    this.envio = 0,
    this.reduccionDeuda = 0,
    this.reintegro = 0,
    this.saldoAnterior = 0,
    this.saldoPosterior = 0,
    this.lineas = const [],
  });
  final double total,
      impuesto,
      envio,
      reduccionDeuda,
      reintegro,
      saldoAnterior,
      saldoPosterior;
  final List<({String descripcion, double cantidad, double total})> lineas;

  factory DevolucionPrevisualizacion.fromJson(Map<String, dynamic> j) =>
      DevolucionPrevisualizacion(
        total: _d(j['total']),
        impuesto: _d(j['impuesto']),
        envio: _d(j['envio']),
        reduccionDeuda: _d(j['reduccionDeuda']),
        reintegro: _d(j['reintegro']),
        saldoAnterior: _d(j['saldoAnterior']),
        saldoPosterior: _d(j['saldoPosterior']),
        lineas: ((j['lineas'] as List?) ?? const [])
            .whereType<Map>()
            .map(
              (e) => (
                descripcion: ((e['descripcion'] as String?) ?? '').toString(),
                cantidad: _d(e['cantidad']),
                total: _d(e['total']),
              ),
            )
            .toList(),
      );
}

class DevolucionCredito {
  const DevolucionCredito({
    required this.id,
    this.loteId = 0,
    this.reintegro = 0,
    this.medioReintegro = '',
  });
  final int id, loteId;
  final double reintegro;
  final String medioReintegro;

  factory DevolucionCredito.fromJson(Map<String, dynamic> j) =>
      DevolucionCredito(
        id: _i(j['id']),
        loteId: _i(j['loteId']),
        reintegro: _d(j['reintegro']),
        medioReintegro: ((j['medioReintegro'] as String?) ?? '').trim(),
      );
}
