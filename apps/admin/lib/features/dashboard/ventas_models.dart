double _d(dynamic v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;
double? _dn(dynamic v) => v is num ? v.toDouble() : null;

/// Indicadores que usa el Dashboard (`IndicadoresVentas`); los calcula el servidor.
class IndicadoresVentas {
  const IndicadoresVentas({
    this.ventaNeta = 0,
    this.ticketsVenta = 0,
    this.ticketPromedio,
  });
  final double ventaNeta, ticketsVenta;
  final double? ticketPromedio;

  factory IndicadoresVentas.fromJson(dynamic j) {
    final m = j is Map ? j : const {};
    return IndicadoresVentas(
      ventaNeta: _d(m['ventaNeta']),
      ticketsVenta: _d(m['ticketsVenta']),
      ticketPromedio: _dn(m['ticketPromedio']),
    );
  }
}

class PuntoVentas {
  const PuntoVentas({required this.desde, required this.ventaNeta});
  final String desde;
  final double ventaNeta;
}

class DepartamentoVentas {
  const DepartamentoVentas({
    required this.id,
    required this.nombre,
    required this.esOtros,
    required this.ventaNeta,
  });
  final int? id;
  final String nombre;
  final bool esOtros;
  final double ventaNeta;
}

class VariacionesVentas {
  const VariacionesVentas({
    this.ventaNeta,
    this.ticketsVenta,
    this.ticketPromedio,
  });
  final double? ventaNeta, ticketsVenta, ticketPromedio;
}

class PeriodoVentasRango {
  const PeriodoVentasRango(this.desde, this.hasta);
  final String desde, hasta;

  /// "2026-12-01 al 2026-12-23" (o la fecha sola si coinciden).
  String get texto => desde == hasta ? desde : '$desde al $hasta';
}

class DashboardVentas {
  const DashboardVentas({
    required this.periodoActual,
    required this.periodoAnterior,
    required this.periodoActualEnCurso,
    required this.actual,
    required this.variaciones,
    required this.serieActual,
    required this.serieAnterior,
    required this.departamentos,
  });

  final PeriodoVentasRango periodoActual, periodoAnterior;
  final bool periodoActualEnCurso;
  final IndicadoresVentas actual;
  final VariacionesVentas variaciones;
  final List<PuntoVentas> serieActual, serieAnterior;
  final List<DepartamentoVentas> departamentos;

  factory DashboardVentas.fromJson(Map<String, dynamic> j) {
    PeriodoVentasRango periodo(dynamic p) => PeriodoVentasRango(
      '${p is Map ? p['desde'] ?? '' : ''}',
      '${p is Map ? p['hasta'] ?? '' : ''}',
    );
    List<PuntoVentas> serie(dynamic s) => (s is List ? s : const [])
        .whereType<Map>()
        .map(
          (p) => PuntoVentas(
            desde: '${p['desde'] ?? ''}',
            ventaNeta: _d((p['valores'] as Map?)?['ventaNeta']),
          ),
        )
        .toList();
    final v = j['variaciones'] is Map ? j['variaciones'] as Map : const {};
    return DashboardVentas(
      periodoActual: periodo(j['periodoActual']),
      periodoAnterior: periodo(j['periodoAnterior']),
      periodoActualEnCurso: j['periodoActualEnCurso'] == true,
      actual: IndicadoresVentas.fromJson(j['actual']),
      variaciones: VariacionesVentas(
        ventaNeta: _dn(v['ventaNetaPorcentaje']),
        ticketsVenta: _dn(v['ticketsVentaPorcentaje']),
        ticketPromedio: _dn(v['ticketPromedioPorcentaje']),
      ),
      serieActual: serie(j['serieActual']),
      serieAnterior: serie(j['serieAnterior']),
      departamentos:
          (j['departamentos'] is List ? j['departamentos'] as List : const [])
              .whereType<Map>()
              .map(
                (d) => DepartamentoVentas(
                  id: (d['departamentoId'] as num?)?.toInt(),
                  nombre: '${d['departamento'] ?? ''}',
                  esOtros: d['esOtros'] == true,
                  ventaNeta: _d((d['valores'] as Map?)?['ventaNeta']),
                ),
              )
              .toList(),
    );
  }
}

enum PeriodoVentas {
  hoy('Hoy'),
  siete('Últimos 7 días'),
  mes('Este mes');

  const PeriodoVentas(this.etiqueta);
  final String etiqueta;

  /// Cuerpo de `POST /Reportes/ventas/dashboard` (`construirRequest`).
  Map<String, dynamic> request(DateTime ahora, String Function(DateTime) ymd) {
    final fin = DateTime(ahora.year, ahora.month, ahora.day);
    final inicio = switch (this) {
      PeriodoVentas.hoy => fin,
      PeriodoVentas.siete => DateTime(fin.year, fin.month, fin.day - 6),
      PeriodoVentas.mes => DateTime(fin.year, fin.month, 1),
    };
    return {
      'fechaDesde': ymd(inicio),
      'fechaHasta': ymd(fin),
      'departamentoId': null,
      'soloSinDepartamento': false,
      'terminalId': null,
      'tipoMovimiento': 'Todos',
      'granularidad': 'Dia',
      'topDepartamentos': 5,
    };
  }
}
