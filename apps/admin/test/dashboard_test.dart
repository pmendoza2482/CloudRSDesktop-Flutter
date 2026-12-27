import 'package:cloudrs_admin/data/formato.dart';
import 'package:cloudrs_admin/features/dashboard/avisos_state.dart';
import 'package:cloudrs_admin/features/dashboard/ventas_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('formato', () {
    test('dinero, número y variación', () {
      expect(dineroL(12524.35), 'L 12,524.35');
      expect(dineroL(null), '—');
      expect(numeroFmt(1234.5), '1,234.5');
      expect(variacionFmt(3.24), '+3.2%');
      expect(variacionFmt(-1), '-1.0%');
      expect(variacionFmt(null), 'No comparable');
    });

    test('fecha larga en español', () {
      expect(
        fechaLarga(DateTime(2026, 12, 23)),
        'miércoles, 23 de diciembre de 2026',
      );
    });
  });

  group('PeriodoVentas.request', () {
    final ahora = DateTime(2026, 12, 23, 15, 30);
    test('hoy', () {
      final r = PeriodoVentas.hoy.request(ahora, ymd);
      expect(r['fechaDesde'], '2026-12-23');
      expect(r['fechaHasta'], '2026-12-23');
      expect(r['tipoMovimiento'], 'Todos');
      expect(r['granularidad'], 'Dia');
      expect(r['topDepartamentos'], 5);
    });
    test('últimos 7 días incluye hoy', () {
      expect(
        PeriodoVentas.siete.request(ahora, ymd)['fechaDesde'],
        '2026-12-17',
      );
    });
    test('mes empieza el día 1', () {
      expect(PeriodoVentas.mes.request(ahora, ymd)['fechaDesde'], '2026-12-01');
    });
    test('7 días cruza de mes', () {
      expect(
        PeriodoVentas.siete.request(DateTime(2026, 3, 3), ymd)['fechaDesde'],
        '2026-02-25',
      );
    });
  });

  test('DashboardVentas.fromJson tolera campos ausentes y nulos', () {
    final v = DashboardVentas.fromJson({
      'periodoActual': {'desde': '2026-12-01', 'hasta': '2026-12-23'},
      'periodoAnterior': {'desde': '2026-11-01', 'hasta': '2026-11-23'},
      'periodoActualEnCurso': true,
      'actual': {'ventaNeta': 100.5, 'ticketsVenta': 4, 'ticketPromedio': null},
      'variaciones': {
        'ventaNetaPorcentaje': 5.5,
        'ticketsVentaPorcentaje': null,
      },
      'serieActual': [
        {
          'desde': '2026-12-01',
          'valores': {'ventaNeta': 10},
        },
        {
          'desde': '2026-12-02',
          'valores': {'ventaNeta': 20},
        },
      ],
      'departamentos': [
        {
          'departamentoId': null,
          'departamento': 'Otros',
          'esOtros': true,
          'valores': {'ventaNeta': 3},
        },
      ],
    });
    expect(v.periodoActual.texto, '2026-12-01 al 2026-12-23');
    expect(v.actual.ventaNeta, 100.5);
    expect(v.actual.ticketPromedio, isNull);
    expect(v.variaciones.ventaNeta, 5.5);
    expect(v.variaciones.ticketsVenta, isNull);
    expect(v.serieActual.length, 2);
    expect(v.serieAnterior, isEmpty);
    expect(v.departamentos.single.esOtros, isTrue);
  });

  group('calcularEstadoAvisos', () {
    ContadorAviso ok(int n) => ContadorAviso(cargando: false, total: n);

    test('suma las categorías accesibles', () {
      final e = calcularEstadoAvisos(
        ContadoresAvisos(
          reposicion: ok(3),
          compras: ok(2),
          cotizaciones: ok(1),
          pedidosWeb: ok(4),
          pedidosWebPorVencer: ok(5),
        ),
      );
      expect(e.total, 15);
      expect(e.parcial, isFalse);
      expect(e.textoInsignia, '15');
    });

    test('sin permiso de cotizaciones o con web inactivo no cuentan', () {
      final c = ContadoresAvisos(
        reposicion: ok(3),
        compras: ok(2),
        cotizaciones: ok(10),
        pedidosWeb: ok(4),
        pedidosWebPorVencer: ok(5),
      );
      final e = calcularEstadoAvisos(
        c,
        tienePermisoCotizaciones: false,
        modulosWebActivos: false,
      );
      expect(e.total, 5);
      expect(e.cotizacionesAccesibles, isFalse);
      expect(e.parcial, isFalse);
    });

    test('un 403 de cotizaciones la excluye', () {
      final c = ContadoresAvisos(
        reposicion: ok(1),
        compras: ok(1),
        cotizaciones: const ContadorAviso(cargando: false, denegado: true),
        pedidosWeb: ok(0),
        pedidosWebPorVencer: ok(0),
      );
      final e = calcularEstadoAvisos(c);
      expect(e.cotizacionesAccesibles, isFalse);
      expect(e.total, 2);
      expect(e.parcial, isFalse);
    });

    test('un fallo nunca es cero: total parcial con asterisco', () {
      final c = ContadoresAvisos(
        reposicion: ok(3),
        compras: const ContadorAviso(cargando: false),
        cotizaciones: ok(0),
        pedidosWeb: ok(0),
        pedidosWebPorVencer: ok(0),
      );
      final e = calcularEstadoAvisos(c);
      expect(e.parcial, isTrue);
      expect(e.textoInsignia, '3*');
    });

    test('sin ningún dato: cargando sin insignia; fallido "?"', () {
      expect(
        calcularEstadoAvisos(const ContadoresAvisos()).textoInsignia,
        isNull,
      );
      const f = ContadorAviso(cargando: false);
      final e = calcularEstadoAvisos(
        const ContadoresAvisos(
          reposicion: f,
          compras: f,
          cotizaciones: f,
          pedidosWeb: f,
          pedidosWebPorVencer: f,
        ),
      );
      expect(e.textoInsignia, '?');
    });

    test('0 sin marcas no muestra insignia y +99 se acota', () {
      final cero = ContadoresAvisos(
        reposicion: ok(0),
        compras: ok(0),
        cotizaciones: ok(0),
        pedidosWeb: ok(0),
        pedidosWebPorVencer: ok(0),
      );
      expect(calcularEstadoAvisos(cero).textoInsignia, isNull);
      final mucho = ContadoresAvisos(
        reposicion: ok(120),
        compras: ok(0),
        cotizaciones: ok(0),
        pedidosWeb: ok(0),
        pedidosWebPorVencer: ok(0),
      );
      expect(calcularEstadoAvisos(mucho).textoInsignia, '99+');
    });
  });
}
