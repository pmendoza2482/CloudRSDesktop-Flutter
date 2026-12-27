import 'package:intl/intl.dart';

final _dinero = NumberFormat('#,##0.00', 'en_US');
final _numero = NumberFormat('#,##0.##', 'en_US');

/// `dinero()` del Dashboard: "L 1,234.56" (— si es nulo).
String dineroL(num? v) => v == null ? '—' : 'L ${_dinero.format(v)}';

/// Número con hasta 2 decimales.
String numeroFmt(num? v) => v == null ? '—' : _numero.format(v);

/// Variación porcentual: "+3.2%" / "No comparable".
String variacionFmt(double? v) => v == null
    ? 'No comparable'
    : '${v >= 0 ? '+' : ''}${v.toStringAsFixed(1)}%';

const _dias = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];
const _meses = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

/// "Martes, 23 de diciembre de 2026" (como `Intl es-HN` con weekday largo).
String fechaLarga(DateTime d) =>
    '${_dias[d.weekday - 1]}, ${d.day} de ${_meses[d.month - 1]} de ${d.year}';

String ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

final _fechaHora = DateFormat('dd/MM/yyyy HH:mm');
final _soloFecha = DateFormat('dd/MM/yyyy');

/// Fecha/hora en la zona de Honduras (UTC-6, sin horario de verano) como `formatBtDateTime`.
/// Un valor sin zona se interpreta como UTC (los campos `*Utc` del backend).
String fechaHoraHn(Object? valor) {
  if (valor is! String || valor.trim().isEmpty) return '';
  final d = DateTime.tryParse(valor);
  if (d == null) return '';
  final utc = d.isUtc
      ? d
      : DateTime.utc(d.year, d.month, d.day, d.hour, d.minute, d.second);
  return _fechaHora.format(utc.subtract(const Duration(hours: 6)));
}

/// Solo la fecha (dd/MM/yyyy), sin conversión de zona.
String soloFecha(DateTime? d) => d == null ? '' : _soloFecha.format(d);

/// Fecha y hora tal cual vienen (la web usa el pipe `date` sin conversión).
String fechaHoraPlana(DateTime? d) => d == null ? '' : _fechaHora.format(d);
