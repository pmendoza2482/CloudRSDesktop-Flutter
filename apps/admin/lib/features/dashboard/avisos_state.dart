import 'package:cloudrs_core/auth/auth_controller.dart';
import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shell/permisos_admin.dart';
import '../shell/shell_state.dart';

/// Horas de anticipación (cotizaciones y pedidos web por vencer).
const horasAnticipacionAvisos = 48;

/// Estado del contador global de una categoría de avisos (`EstadoContador`).
/// Un fallo nunca se convierte en cero: se conserva el último valor marcado como desactualizado.
class ContadorAviso {
  const ContadorAviso({
    this.cargando = true,
    this.total,
    this.desactualizado = false,
    this.denegado = false,
  });

  /// Primera carga en curso y todavía sin ningún valor.
  final bool cargando;

  /// `totalAlertas` del resumen; null = sin dato.
  final int? total;
  final bool desactualizado;

  /// El servidor respondió 403: no es cero alertas ni un error de red.
  final bool denegado;
}

class ContadoresAvisos {
  const ContadoresAvisos({
    this.reposicion = const ContadorAviso(),
    this.compras = const ContadorAviso(),
    this.cotizaciones = const ContadorAviso(),
    this.pedidosWeb = const ContadorAviso(),
    this.pedidosWebPorVencer = const ContadorAviso(),
  });
  final ContadorAviso reposicion,
      compras,
      cotizaciones,
      pedidosWeb,
      pedidosWebPorVencer;

  ContadoresAvisos con(String k, ContadorAviso c) => ContadoresAvisos(
    reposicion: k == 'reposicion' ? c : reposicion,
    compras: k == 'compras' ? c : compras,
    cotizaciones: k == 'cotizaciones' ? c : cotizaciones,
    pedidosWeb: k == 'pedidosWeb' ? c : pedidosWeb,
    pedidosWebPorVencer: k == 'pedidosWebPorVencer' ? c : pedidosWebPorVencer,
  );
}

/// Contadores de todas las categorías del botón Notificaciones (`EstadoAvisos`).
class EstadoAvisos {
  const EstadoAvisos({
    required this.contadores,
    required this.cotizacionesAccesibles,
    required this.modulosWebActivos,
    required this.total,
    required this.parcial,
    required this.desactualizado,
    required this.cargando,
  });

  final ContadoresAvisos contadores;

  /// false si el usuario no puede consultar cotizaciones (sin permiso o 403): no cuenta ni se muestra.
  final bool cotizacionesAccesibles;

  /// false excluye las categorías de pedidos web del total.
  final bool modulosWebActivos;
  final int total;

  /// Alguna categoría accesible no tiene valor: el total es parcial.
  final bool parcial;
  final bool desactualizado;
  final bool cargando;

  ContadorAviso get reposicion => contadores.reposicion;
  ContadorAviso get compras => contadores.compras;
  ContadorAviso get cotizaciones => contadores.cotizaciones;
  ContadorAviso get pedidosWeb => contadores.pedidosWeb;
  ContadorAviso get pedidosWebPorVencer => contadores.pedidosWebPorVencer;

  /// Texto de la insignia del botón Notificaciones (`textoContador`); null = sin insignia.
  String? get textoInsignia {
    if (cargando) return null;
    final hayAlguno =
        reposicion.total != null ||
        compras.total != null ||
        (cotizacionesAccesibles && cotizaciones.total != null) ||
        (modulosWebActivos &&
            (pedidosWeb.total != null || pedidosWebPorVencer.total != null));
    if (!hayAlguno) return '?';
    final marca = parcial || desactualizado ? '*' : '';
    if (total <= 0) return marca.isNotEmpty ? '0$marca' : null;
    return '${total > 99 ? '99+' : total}$marca';
  }
}

/// Equivale a `calcularEstadoAvisos` de la web. Una categoría sin permiso (o 403) se excluye por completo.
EstadoAvisos calcularEstadoAvisos(
  ContadoresAvisos c, {
  bool tienePermisoCotizaciones = true,
  bool modulosWebActivos = true,
}) {
  final cotizacionesAccesibles =
      tienePermisoCotizaciones && !c.cotizaciones.denegado;
  final accesibles = <ContadorAviso>[
    c.reposicion,
    c.compras,
    if (cotizacionesAccesibles) c.cotizaciones,
    if (modulosWebActivos) ...[c.pedidosWeb, c.pedidosWebPorVencer],
  ];
  final conValor = accesibles.map((a) => a.total).whereType<int>().toList();
  return EstadoAvisos(
    contadores: c,
    cotizacionesAccesibles: cotizacionesAccesibles,
    modulosWebActivos: modulosWebActivos,
    total: conValor.fold<int>(0, (a, b) => a + b),
    parcial: conValor.length < accesibles.length,
    desactualizado: accesibles.any((a) => a.desactualizado),
    cargando: conValor.isEmpty && accesibles.any((a) => a.cargando),
  );
}

class AvisosNotifier extends Notifier<ContadoresAvisos> {
  final _seq = <String, int>{};

  @override
  ContadoresAvisos build() => const ContadoresAvisos();

  Dio get _dio => ref.read(dioProvider);

  Future<int> _resumen(String ruta, [Map<String, dynamic>? query]) async {
    try {
      final r = await _dio.get<dynamic>(
        '/Notificaciones/$ruta/resumen',
        queryParameters: query,
      );
      final d = r.data is Map ? r.data as Map : null;
      final data = d?['data'];
      if (d?['success'] == true && data is Map && data['totalAlertas'] is num) {
        return (data['totalAlertas'] as num).toInt();
      }
      throw ApiException('Respuesta inválida del servidor.', statusCode: 500);
    } on DioException catch (e) {
      throw ApiException.desde(e);
    }
  }

  /// Una nueva actualización invalida la anterior: una respuesta tardía no pisa a la reciente.
  Future<void> _cargar(String clave, Future<int> Function() consulta) async {
    final n = (_seq[clave] ?? 0) + 1;
    _seq[clave] = n;
    try {
      final total = await consulta();
      if (_seq[clave] != n) return;
      state = state.con(clave, ContadorAviso(cargando: false, total: total));
    } on ApiException catch (e) {
      if (_seq[clave] != n) return;
      if (e.statusCode == 403) {
        state = state.con(
          clave,
          const ContadorAviso(cargando: false, denegado: true),
        );
      } else {
        final previo = _leer(clave);
        state = state.con(
          clave,
          ContadorAviso(
            cargando: false,
            total: previo.total,
            desactualizado: true,
          ),
        );
      }
    }
  }

  ContadorAviso _leer(String k) => switch (k) {
    'reposicion' => state.reposicion,
    'compras' => state.compras,
    'cotizaciones' => state.cotizaciones,
    'pedidosWeb' => state.pedidosWeb,
    _ => state.pedidosWebPorVencer,
  };

  /// Renueva los contadores de todas las categorías accesibles (cada una independiente de las demás).
  void refrescar() {
    if (!ref.read(authControllerProvider).autenticado) return;
    _cargar('reposicion', () => _resumen('reposicion'));
    _cargar(
      'compras',
      () => _resumen('compras-pendientes', {'diasMinimos': 0}),
    );
    // Con los módulos web inactivos las categorías de pedidos web ni se muestran ni se consultan.
    if (ref.read(modulosWebActivosProvider)) {
      _cargar('pedidosWeb', () => _resumen('pedidos-web-nuevos'));
      _cargar(
        'pedidosWebPorVencer',
        () => _resumen('pedidos-web-por-vencer', {
          'horasAnticipacion': horasAnticipacionAvisos,
        }),
      );
    }
    // Sin cotizaciones.consultar no se consulta: evita un 403 seguro en cada navegación.
    if (ref
        .read(authControllerProvider)
        .tiene(PermisosAdmin.cotizacionesConsultar)) {
      _cargar(
        'cotizaciones',
        () => _resumen('cotizaciones-por-vencer', {
          'horasAnticipacion': horasAnticipacionAvisos,
        }),
      );
    }
  }
}

final avisosNotifierProvider =
    NotifierProvider<AvisosNotifier, ContadoresAvisos>(AvisosNotifier.new);

/// Estado calculado que consumen el Dashboard y la insignia de Notificaciones.
final estadoAvisosProvider = Provider<EstadoAvisos>((ref) {
  final c = ref.watch(avisosNotifierProvider);
  final tiene = ref.watch(
    authControllerProvider.select(
      (a) => a.tiene(PermisosAdmin.cotizacionesConsultar),
    ),
  );
  return calcularEstadoAvisos(
    c,
    tienePermisoCotizaciones: tiene,
    modulosWebActivos: ref.watch(modulosWebActivosProvider),
  );
});
