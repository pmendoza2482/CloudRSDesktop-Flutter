import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/formato.dart';
import 'ventas_models.dart';

class DashboardEstado {
  const DashboardEstado({
    this.periodo = PeriodoVentas.mes,
    this.ventas,
    this.cargando = false,
    this.error = '',
    this.denegado = false,
    this.actualizado,
  });

  final PeriodoVentas periodo;
  final DashboardVentas? ventas;
  final bool cargando;
  final String error;

  /// 403: el usuario no puede ver ventas; se explica y no se reintenta.
  final bool denegado;
  final DateTime? actualizado;

  DashboardEstado copyWith({
    PeriodoVentas? periodo,
    DashboardVentas? ventas,
    bool borrarVentas = false,
    bool? cargando,
    String? error,
    bool? denegado,
    DateTime? actualizado,
  }) => DashboardEstado(
    periodo: periodo ?? this.periodo,
    ventas: borrarVentas ? null : (ventas ?? this.ventas),
    cargando: cargando ?? this.cargando,
    error: error ?? this.error,
    denegado: denegado ?? this.denegado,
    actualizado: actualizado ?? this.actualizado,
  );
}

class DashboardController extends Notifier<DashboardEstado> {
  int _seq = 0;

  @override
  DashboardEstado build() => const DashboardEstado();

  /// Cambiar de periodo o actualizar cancela la consulta anterior: una respuesta tardía no pisa a la nueva.
  Future<void> cargar() async {
    final n = ++_seq;
    final periodo = state.periodo;
    state = state.copyWith(cargando: true, error: '');
    try {
      final r = await ref
          .read(dioProvider)
          .post<dynamic>(
            '/Reportes/ventas/dashboard',
            data: periodo.request(DateTime.now(), ymd),
          );
      if (n != _seq) return;
      final m = r.data is Map ? r.data as Map : null;
      final data = m?['data'];
      if (m?['success'] != true || data is! Map) {
        state = state.copyWith(
          cargando: false,
          borrarVentas: true,
          error: 'No fue posible obtener las ventas del periodo. Intente de nuevo.',
        );
        return;
      }
      state = state.copyWith(
        cargando: false,
        denegado: false,
        ventas: DashboardVentas.fromJson(Map<String, dynamic>.from(data)),
        actualizado: DateTime.now(),
      );
    } on DioException catch (e) {
      if (n != _seq) return;
      final status = ApiException.desde(e).statusCode;
      if (status == 403) {
        state = state.copyWith(
          cargando: false,
          denegado: true,
          borrarVentas: true,
          error: '',
        );
      } else {
        state = state.copyWith(
          cargando: false,
          error: status == 401
              ? 'La sesión no es válida. Vuelva a iniciar sesión.'
              : 'No fue posible obtener las ventas del periodo. Intente de nuevo.',
        );
      }
    }
  }

  void cambiarPeriodo(PeriodoVentas p) {
    if (state.periodo == p && state.ventas != null) return;
    state = state.copyWith(periodo: p);
    cargar();
  }
}

final dashboardControllerProvider =
    NotifierProvider<DashboardController, DashboardEstado>(
      DashboardController.new,
    );
