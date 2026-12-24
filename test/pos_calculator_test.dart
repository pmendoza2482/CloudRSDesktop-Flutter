import 'package:cloudrsdesktop/core/utils/money.dart';
import 'package:cloudrsdesktop/features/pos/domain/cart_line.dart';
import 'package:cloudrsdesktop/features/pos/domain/pos_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

CartLine linea({double precio = 100, double cantidad = 1, double? completo, int impuestoId = 1}) =>
    CartLine(
      articuloId: 1,
      codigo: 'A1',
      descripcion: 'Artículo',
      precio: precio,
      precioCompleto: completo ?? precio,
      impuestoId: impuestoId,
      cantidad: cantidad,
    );

void calcular(CartLine l, {double tasa = 15, bool incluido = false, bool dev = false}) =>
    PosCalculator.recalcularLinea(l,
        impuestoPorcentaje: tasa, impuestoIncluidoEnPrecio: incluido, modoDevolucion: dev);

void main() {
  group('round2 (paridad con Math.round de JS)', () {
    test('redondea .5 hacia +infinito', () {
      expect(round2(1.005), 1.01); // JS: Math.round((1.005+EPSILON)*100)/100 = 1.01
      expect(round2(2.675), 2.68);
      expect(round2(-0.125), -0.12); // Math.round(-12.5) = -12 en JS (hacia +infinito)
      expect(round2(0.125), 0.13);
    });
    test('valores inválidos dan 0', () {
      expect(round2(double.nan), 0);
      expect(round2(double.infinity), 0);
    });
  });

  group('recalcularLinea', () {
    test('impuesto NO incluido en el precio', () {
      final l = linea(precio: 100, cantidad: 2);
      calcular(l);
      expect(l.subtotalUnitario, 100);
      expect(l.impuestoUnitario, 15);
      expect(l.totalUnitario, 115);
      expect(l.subtotal, 200);
      expect(l.total, 230);
    });

    test('impuesto incluido en el precio', () {
      final l = linea(precio: 115);
      calcular(l, incluido: true);
      expect(l.totalUnitario, 115);
      expect(l.subtotalUnitario, 100);
      expect(l.impuestoUnitario, 15);
    });

    test('los unitarios se redondean ANTES de multiplicar por la cantidad', () {
      // 9.99 * 15% = 1.4985 -> 1.50 unitario; x3 = 4.50 (no 4.4955 -> 4.50 por casualidad)
      final l = linea(precio: 9.99, cantidad: 3);
      calcular(l);
      expect(l.impuestoUnitario, 1.5);
      expect(l.totalUnitario, 11.49);
      expect(l.total, round2(11.49 * 3)); // 34.47
      expect(l.total, 34.47);
    });

    test('caso donde redondear después daría distinto resultado', () {
      // precio 0.33, tasa 15% -> impuesto unitario 0.0495 -> 0.05; total unitario 0.38
      // x 100 unidades: 38.00 (si se redondeara al final sería 37.95).
      final l = linea(precio: 0.33, cantidad: 100);
      calcular(l);
      expect(l.totalUnitario, 0.38);
      expect(l.total, 38.0);
    });

    test('sin impuesto (impuestoId 0 / tasa 0)', () {
      final l = linea(precio: 50, cantidad: 3, impuestoId: 0);
      calcular(l, tasa: 0);
      expect(l.impuestoUnitario, 0);
      expect(l.total, 150);
    });

    test('cantidad mínima 0.01 y cero se trata como 1', () {
      final a = linea(cantidad: 0.001);
      calcular(a);
      expect(a.cantidad, 0.01);
      final b = linea(cantidad: 0);
      calcular(b);
      expect(b.cantidad, 1);
    });

    test('devolución: cantidad negativa y totales negativos', () {
      final l = linea(precio: 100, cantidad: 2);
      calcular(l, dev: true);
      expect(l.cantidad, -2);
      expect(l.total, -230);
      expect(l.subtotal, -200);
    });

    test('precio negativo se usa en valor absoluto', () {
      final l = linea(precio: -100, cantidad: -1);
      calcular(l);
      expect(l.cantidad, -1);
      expect(l.total, -115);
    });
  });

  group('totales del documento', () {
    test('subtotal, impuesto (= total - subtotal) y total', () {
      final a = linea(precio: 100, cantidad: 1)..cantidad = 1;
      final b = linea(precio: 9.99, cantidad: 3);
      calcular(a);
      calcular(b);
      final ls = [a, b];
      expect(PosCalculator.subtotal(ls), round2(100 + 29.97).toDouble());
      expect(round2(PosCalculator.impuesto(ls)), round2(ls.fold(0.0, (x, l) => x + l.total - l.subtotal)));
      expect(round2(PosCalculator.total(ls)), round2(115 + 34.47));
    });

    test('ahorro por oferta y su signo en devolución', () {
      final l = linea(precio: 80, cantidad: 2, completo: 100);
      calcular(l);
      expect(PosCalculator.ahorro([l], modoDevolucion: false), 40);
      expect(PosCalculator.ahorro([l], modoDevolucion: true), -40);
    });

    test('un precio mayor al completo no genera ahorro', () {
      final l = linea(precio: 120, cantidad: 1, completo: 100);
      calcular(l);
      expect(PosCalculator.ahorro([l], modoDevolucion: false), 0);
    });
  });
}
