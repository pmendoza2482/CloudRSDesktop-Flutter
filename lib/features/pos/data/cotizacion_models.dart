import 'package:intl/intl.dart';

double _d(dynamic v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;
int _i(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;
int? _iN(dynamic v) =>
    v == null ? null : (v is num ? v.toInt() : int.tryParse('$v'));
String _s(dynamic v) => v == null ? '' : '$v';

/// El backend envía fechas UTC; si llegan sin zona se interpretan como UTC.
DateTime? _utc(String? iso) {
  if (iso == null || iso.trim().isEmpty) return null;
  final t = iso.trim();
  final tieneZona = t.endsWith('Z') || RegExp(r'[+-]\d{2}:?\d{2}$').hasMatch(t);
  return DateTime.tryParse(tieneZona ? t : '${t}Z');
}

/// Estados que expone la API (`EstadoCotizacion`).
const estadosCotizacion = ['Emitida', 'Vencida', 'Convertida', 'Anulada'];

class CotizacionCalculoPos {
  const CotizacionCalculoPos({
    required this.subtotalUnitario,
    required this.impuestoUnitario,
    required this.totalUnitario,
    required this.impuestoSobreVentas,
  });
  final double subtotalUnitario,
      impuestoUnitario,
      totalUnitario,
      impuestoSobreVentas;

  factory CotizacionCalculoPos.fromJson(Map<String, dynamic> j) =>
      CotizacionCalculoPos(
        subtotalUnitario: _nan(j['subtotalUnitario']),
        impuestoUnitario: _nan(j['impuestoUnitario']),
        totalUnitario: _nan(j['totalUnitario']),
        impuestoSobreVentas: _nan(j['impuestoSobreVentas']),
      );

  /// Un valor ausente es inválido (no se asume 0): la validación fiscal lo detecta.
  static double _nan(dynamic v) => v is num ? v.toDouble() : double.nan;
}

class CotizacionImpuestoPos {
  const CotizacionImpuestoPos({required this.impuestoId, required this.total});
  final int impuestoId;
  final double total;

  factory CotizacionImpuestoPos.fromJson(Map<String, dynamic> j) =>
      CotizacionImpuestoPos(
        impuestoId: _i(j['impuestoId']),
        total: _d(j['total']),
      );
}

class CotizacionDetalle {
  const CotizacionDetalle({
    required this.renglon,
    required this.articuloId,
    required this.codigo,
    required this.descripcion,
    required this.cantidad,
    required this.precioCompleto,
    required this.precio,
    this.impuestoId,
    this.tasaImpuesto = 0,
    this.subtotal = 0,
    this.descuento = 0,
    this.impuesto = 0,
    this.total = 0,
    this.calculoPos,
  });
  final int renglon, articuloId;
  final String codigo, descripcion;
  final double cantidad,
      precioCompleto,
      precio,
      subtotal,
      descuento,
      impuesto,
      total;
  final int? impuestoId;
  final double tasaImpuesto;
  final CotizacionCalculoPos? calculoPos;

  factory CotizacionDetalle.fromJson(Map<String, dynamic> j) =>
      CotizacionDetalle(
        renglon: _i(j['renglon']),
        articuloId: _i(j['articuloId']),
        codigo: _s(j['codigo']),
        descripcion: _s(j['descripcion']),
        cantidad: _d(j['cantidad']),
        precioCompleto: _d(j['precioCompleto']),
        precio: _d(j['precio']),
        impuestoId: _iN(j['impuestoId']),
        tasaImpuesto: _d(j['tasaImpuesto']),
        subtotal: _d(j['subtotal']),
        descuento: _d(j['descuento']),
        impuesto: _d(j['impuesto']),
        total: _d(j['total']),
        calculoPos: j['calculoPos'] is Map
            ? CotizacionCalculoPos.fromJson(
                Map<String, dynamic>.from(j['calculoPos'] as Map),
              )
            : null,
      );
}

class Cotizacion {
  const Cotizacion({
    required this.id,
    required this.numero,
    this.fechaUtc = '',
    this.venceUtc = '',
    this.estado = 'Emitida',
    this.clienteId,
    this.nombreCliente = '',
    this.contacto = '',
    this.tienda = '',
    this.direccion = '',
    this.telefono = '',
    this.correo = '',
    this.moneda = 'HNL',
    this.observaciones = '',
    this.condiciones = '',
    this.impuestoIncluidoEnPrecio = false,
    this.subtotal = 0,
    this.descuento = 0,
    this.impuestos = 0,
    this.total = 0,
    this.transaccionId,
    this.motivoAnulacion,
    this.detalles = const [],
    this.impuestoTotalPos,
  });
  final int id;
  final String numero, fechaUtc, venceUtc, estado, nombreCliente, contacto;
  final String tienda,
      direccion,
      telefono,
      correo,
      moneda,
      observaciones,
      condiciones;
  final int? clienteId, transaccionId;
  final bool impuestoIncluidoEnPrecio;
  final double subtotal, descuento, impuestos, total;
  final String? motivoAnulacion;
  final List<CotizacionDetalle> detalles;

  /// null = el backend no lo envió (cotización incompatible con el POS).
  final List<CotizacionImpuestoPos>? impuestoTotalPos;

  factory Cotizacion.fromJson(Map<String, dynamic> j) {
    final det =
        ((j['detalles'] as List?) ?? const [])
            .map(
              (e) => CotizacionDetalle.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList()
          ..sort((a, b) => a.renglon.compareTo(b.renglon));
    return Cotizacion(
      id: _i(j['id']),
      numero: _s(j['numero']),
      fechaUtc: _s(j['fechaUtc']),
      venceUtc: _s(j['venceUtc']),
      estado: _s(j['estado']).isEmpty ? 'Emitida' : _s(j['estado']),
      clienteId: _iN(j['clienteId']),
      nombreCliente: _s(j['nombreCliente']),
      contacto: _s(j['contacto']),
      tienda: _s(j['tienda']),
      direccion: _s(j['direccion']),
      telefono: _s(j['telefono']),
      correo: _s(j['correo']),
      moneda: _s(j['moneda']).isEmpty ? 'HNL' : _s(j['moneda']),
      observaciones: _s(j['observaciones']),
      condiciones: _s(j['condiciones']),
      impuestoIncluidoEnPrecio: j['impuestoIncluidoEnPrecio'] == true,
      subtotal: _d(j['subtotal']),
      descuento: _d(j['descuento']),
      impuestos: _d(j['impuestos']),
      total: _d(j['total']),
      transaccionId: _iN(j['transaccionId']),
      motivoAnulacion: j['motivoAnulacion'] as String?,
      detalles: det,
      impuestoTotalPos: j['impuestoTotalPos'] is List
          ? (j['impuestoTotalPos'] as List)
                .map(
                  (e) => CotizacionImpuestoPos.fromJson(
                    Map<String, dynamic>.from(e as Map),
                  ),
                )
                .toList()
          : null,
    );
  }

  /// Estado a mostrar: una cotización "Emitida" cuya vigencia ya pasó se ve como "Vencida"
  /// (equivale a `estadoCotizacion()` del servicio de documentos web).
  String get estadoVisible {
    if (estado != 'Emitida') return estado;
    final v = _utc(venceUtc);
    return v != null && v.isBefore(DateTime.now().toUtc()) ? 'Vencida' : estado;
  }
}

class CotizacionResumen {
  const CotizacionResumen({
    required this.id,
    required this.numero,
    this.fechaUtc = '',
    this.venceUtc = '',
    this.estadoEfectivo = 'Emitida',
    this.nombreCliente = '',
    this.total = 0,
    this.moneda = 'HNL',
  });
  final int id;
  final String numero,
      fechaUtc,
      venceUtc,
      estadoEfectivo,
      nombreCliente,
      moneda;
  final double total;

  factory CotizacionResumen.fromJson(Map<String, dynamic> j) =>
      CotizacionResumen(
        id: _i(j['id']),
        numero: _s(j['numero']),
        fechaUtc: _s(j['fechaUtc']),
        venceUtc: _s(j['venceUtc']),
        estadoEfectivo: _s(j['estadoEfectivo']),
        nombreCliente: _s(j['nombreCliente']),
        total: _d(j['total']),
        moneda: _s(j['moneda']).isEmpty ? 'HNL' : _s(j['moneda']),
      );
}

class DisponibilidadCotizacion {
  const DisponibilidadCotizacion({
    required this.renglon,
    required this.articuloId,
    this.cantidadSolicitadaArticulo = 0,
    this.cantidadDisponible = 0,
    this.cantidadFaltante = 0,
    this.hayInventarioDisponible = false,
    this.requiereSerie = false,
    this.motivo,
  });
  final int renglon, articuloId;
  final double cantidadSolicitadaArticulo, cantidadDisponible, cantidadFaltante;
  final bool hayInventarioDisponible, requiereSerie;
  final String? motivo;

  factory DisponibilidadCotizacion.fromJson(Map<String, dynamic> j) =>
      DisponibilidadCotizacion(
        renglon: _i(j['renglon']),
        articuloId: _i(j['articuloId']),
        cantidadSolicitadaArticulo: _d(j['cantidadSolicitadaArticulo']),
        cantidadDisponible: _d(j['cantidadDisponible']),
        cantidadFaltante: _d(j['cantidadFaltante']),
        hayInventarioDisponible: j['hayInventarioDisponible'] == true,
        requiereSerie: j['requiereSerie'] == true,
        motivo: j['motivo'] as String?,
      );
}

class CotizacionRecuperada {
  const CotizacionRecuperada({
    required this.cotizacion,
    required this.estadoEfectivo,
    required this.puedeConvertirse,
    this.inventarioConsultadoUtc = '',
    this.disponibilidad = const [],
  });
  final Cotizacion cotizacion;
  final String estadoEfectivo, inventarioConsultadoUtc;
  final bool puedeConvertirse;
  final List<DisponibilidadCotizacion> disponibilidad;

  CotizacionRecuperada conPuedeConvertirse(bool v) => CotizacionRecuperada(
    cotizacion: cotizacion,
    estadoEfectivo: estadoEfectivo,
    puedeConvertirse: v,
    inventarioConsultadoUtc: inventarioConsultadoUtc,
    disponibilidad: disponibilidad,
  );

  factory CotizacionRecuperada.fromJson(Map<String, dynamic> j) =>
      CotizacionRecuperada(
        cotizacion: Cotizacion.fromJson(
          Map<String, dynamic>.from(j['cotizacion'] as Map),
        ),
        estadoEfectivo: _s(j['estadoEfectivo']),
        puedeConvertirse: j['puedeConvertirse'] == true,
        inventarioConsultadoUtc: _s(j['inventarioConsultadoUtc']),
        disponibilidad: ((j['disponibilidad'] as List?) ?? const [])
            .map(
              (e) => DisponibilidadCotizacion.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList(),
      );

  /// `resumenDisponibilidadCotizacion`: totales por artículo, sin duplicar renglones.
  String get resumenDisponibilidad {
    final afectados = <int, double>{};
    for (final d in disponibilidad.where((d) => !d.hayInventarioDisponible)) {
      final prev = afectados[d.articuloId] ?? 0;
      afectados[d.articuloId] = d.cantidadFaltante > prev
          ? d.cantidadFaltante
          : prev;
    }
    final faltantes = afectados.values.fold<double>(0, (a, b) => a + b);
    return '${afectados.length} artículos con incidencias · ${_num(faltantes)} unidades faltantes (sin duplicar renglones).';
  }

  static String _num(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
}

class PaginaCotizaciones {
  const PaginaCotizaciones({
    this.items = const [],
    this.totalItems = 0,
    this.totalPages = 0,
    this.currentPage = 1,
  });
  final List<CotizacionResumen> items;
  final int totalItems, totalPages, currentPage;

  factory PaginaCotizaciones.fromJson(Map<String, dynamic> j) =>
      PaginaCotizaciones(
        items: ((j['items'] as List?) ?? const [])
            .map(
              (e) => CotizacionResumen.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList(),
        totalItems: _i(j['totalItems']),
        totalPages: _i(j['totalPages']),
        currentPage: j['currentPage'] == null ? 1 : _i(j['currentPage']),
      );
}

/// Cuerpo de `POST /cotizaciones`.
class CrearCotizacion {
  CrearCotizacion({
    this.clienteId,
    this.nombreCliente = '',
    this.contacto = '',
    this.observaciones = '',
    this.venceUtc,
    required this.detalles,
  });
  int? clienteId;
  String nombreCliente, contacto, observaciones;
  String? venceUtc;
  final List<
    ({int articuloId, double cantidad, double precioCompleto, double precio})
  >
  detalles;

  Map<String, dynamic> toJson() => {
    'clienteId': clienteId,
    'nombreCliente': nombreCliente,
    'contacto': contacto,
    'observaciones': observaciones,
    if (venceUtc != null) 'venceUtc': venceUtc,
    'detalles': [
      for (final d in detalles)
        {
          'articuloId': d.articuloId,
          'cantidad': d.cantidad,
          'precioCompleto': d.precioCompleto,
          'precio': d.precio,
        },
    ],
  };
}

/// `fechaCotizacion`: fecha y hora local del documento (dd/MM/yyyy hh:mm a).
String fechaCotizacion(String? iso) {
  if (iso == null || iso.trim().isEmpty) return '';
  final d = _utc(iso);
  if (d == null) return iso;
  return DateFormat('dd/MM/yyyy hh:mm a', 'en_US').format(d.toLocal());
}
