import '../../data/formato.dart';

/// Tipo de dato de una columna de reporte (define formato en pantalla y exportación).
enum TipoCol {
  texto,
  fechaHora,
  fechaSola,
  dinero,
  numero,
  entero,

  /// Fracción (0.25 = 25%): ventas detalladas (`profitMargin`).
  fraccion,

  /// Ya viene en escala 0-100 (`margenPorcentaje`).
  porcentaje,
}

class ColRep {
  const ColRep(this.key, this.label, {this.tipo = TipoCol.texto, this.sortKey});
  final String key, label;
  final TipoCol tipo;

  /// Nombre aceptado por el backend en `sortField`; `null` = la columna no se ordena.
  final String? sortKey;

  bool get derecha => switch (tipo) {
    TipoCol.texto || TipoCol.fechaHora || TipoCol.fechaSola => false,
    _ => true,
  };
}

double? numeroDe(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse('$v');
}

/// Texto de una celda para pantalla/PDF. Los nulos numéricos salen vacíos (nunca 0).
String formatearCelda(ColRep c, dynamic v) {
  if (v == null) return '';
  switch (c.tipo) {
    case TipoCol.texto:
      return '$v';
    case TipoCol.fechaHora:
      return fechaHoraHn(v);
    case TipoCol.fechaSola:
      final s = '$v';
      return s.length >= 10 ? s.substring(0, 10) : s;
    case TipoCol.dinero:
      final n = numeroDe(v);
      return n == null ? '' : dineroL(n);
    case TipoCol.numero:
      final n = numeroDe(v);
      return n == null ? '' : numeroFmt(n);
    case TipoCol.entero:
      final n = numeroDe(v);
      return n == null ? '' : '${n.round()}';
    case TipoCol.fraccion:
      final n = numeroDe(v);
      return n == null ? '' : '${(n * 100).toStringAsFixed(2)}%';
    case TipoCol.porcentaje:
      final n = numeroDe(v);
      return n == null ? '' : '${n.toStringAsFixed(2)}%';
  }
}

/// Resultado de una consulta de reporte.
class ReporteTabla {
  const ReporteTabla({
    required this.filas,
    required this.totalItems,
    required this.totalPaginas,
    required this.paginaActual,
    this.totales,
  });
  final List<Map<String, dynamic>> filas;
  final int totalItems, totalPaginas, paginaActual;

  /// Totales del conjunto filtrado completo (calculados por el backend o por el cliente).
  final Map<String, dynamic>? totales;
}

/// Opción de un combo de parámetros (valor que se envía + texto visible).
class OpcionRep {
  const OpcionRep(this.valor, this.texto);
  final String valor, texto;
}

enum TipoParam { texto, fecha, combo }

class DefParam {
  const DefParam(
    this.key,
    this.etiqueta,
    this.tipo, {
    this.opciones,
    this.valorInicial = '',
  });
  final String key, etiqueta;
  final TipoParam tipo;

  /// Opciones fijas (combos pequeños); las dinámicas llegan por `OpcionesParams`.
  final List<OpcionRep>? opciones;
  final String valorInicial;
}

/// Parámetro agregado por el usuario en el panel lateral.
class ParamActivo {
  ParamActivo(
    this.id,
    this.def, {
    this.join = 'AND',
    this.op = '>=',
    this.valor = '',
  });
  final int id;
  final DefParam def;
  String join, op, valor;

  bool get valido => valor.trim().isNotEmpty;
}

/// Datos de una consulta (pantalla o exportación).
class ConsultaRep {
  const ConsultaRep({
    required this.params,
    required this.pagina,
    required this.tamano,
    required this.sortField,
    required this.desc,
  });
  final List<ParamActivo> params;
  final int pagina, tamano;
  final String? sortField;
  final bool desc;

  List<ParamActivo> get validos => params.where((p) => p.valido).toList();
}

/// Texto "Filtros: ..." de encabezado de exportaciones.
String textoFiltros(
  List<ParamActivo> params, {
  bool conJoin = true,
  String Function(ParamActivo p)? valorVisible,
}) {
  final v = params.where((p) => p.valido).toList();
  if (v.isEmpty) return '';
  final partes = <String>[];
  for (var i = 0; i < v.length; i++) {
    final p = v[i];
    final join = (i == 0 || !conJoin) ? '' : '${p.join} ';
    final val = valorVisible?.call(p) ?? p.valor.trim();
    final op = p.def.tipo == TipoParam.fecha ? p.op : '=';
    partes.add('$join${p.def.etiqueta} $op $val');
  }
  return 'Filtros: ${partes.join(' ')}';
}
