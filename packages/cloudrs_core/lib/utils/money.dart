import 'package:intl/intl.dart';

/// Redondeo a 2 decimales idéntico a `round2` del POS web
/// (`Math.round((n + EPSILON) * 100) / 100`, que redondea .5 hacia +infinito).
double round2(num value) {
  final n = value.toDouble();
  if (n.isNaN || n.isInfinite) return 0;
  return _jsRound((n + 2.220446049250313e-16) * 100) / 100;
}

/// `Math.round` de JavaScript: .5 siempre hacia +infinito (Dart redondea .5 lejos de 0).
double _jsRound(double x) => (x + 0.5).floorToDouble();

final _monedaHnl = NumberFormat.currency(
  locale: 'en_US',
  symbol: 'L',
  decimalDigits: 2,
);
final _miles = NumberFormat('#,##0.00', 'en_US');

/// Equivale al pipe `currency:'HNL':'symbol':'1.2-2'` de Angular (L 1,234.50).
String formatoMoneda(num v) => _monedaHnl.format(v);

/// `formatMiles` del POS web: separador de miles y 2 decimales.
String formatoMiles(num? v) => _miles.format(v ?? 0);

/// Interpreta texto de monto con separador de miles ("1,234.50"). Devuelve 0 si no es número.
double parseMonto(String? s) {
  final n = double.tryParse((s ?? '').replaceAll(',', '').trim());
  return n ?? 0;
}
