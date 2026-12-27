import 'package:cloudrs_core/auth/auth_controller.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../../data/formato.dart';
import '../../ui/admin_ui.dart';
import '../shell/rutas_admin.dart';
import '../shell/shell_state.dart';
import '../notificaciones/notificaciones_panel.dart';
import 'avisos_state.dart';
import 'dashboard_controller.dart';
import 'grafico_tendencia.dart';
import 'ventas_models.dart';

/// Portada de Administración (`DashboardsComponent`): accesos rápidos, avisos y ventas del periodo.
class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(avisosNotifierProvider.notifier).refrescar();
      ref.read(dashboardControllerProvider.notifier).cargar();
    });
  }

  void _actualizar() {
    ref.read(dashboardControllerProvider.notifier).cargar();
    ref.read(avisosNotifierProvider.notifier).refrescar();
  }

  @override
  Widget build(BuildContext context) {
    final u = ref.watch(authControllerProvider).usuario;
    final tienda = ref.watch(tiendaNombreProvider);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Bienvenido, ${u?.nombreCompleto ?? ''}',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 2),
          Text(
            '${fechaLarga(DateTime.now())}${tienda.isEmpty ? '' : ' · $tienda'}',
            style: const TextStyle(fontSize: 13.5, color: Tk.textoSuave),
          ),
          const SizedBox(height: 24),
          const _Titulo('Accesos rápidos'),
          _accesos(),
          const SizedBox(height: 24),
          const _Titulo('Requiere atención'),
          _Atencion(),
          const SizedBox(height: 8),
          const Text(
            'Cada tarjeta abre el detalle en Notificaciones. Las cotizaciones consideran las próximas $horasAnticipacionAvisos horas.',
            style: TextStyle(fontSize: 13, color: Tk.textoSuave),
          ),
          const SizedBox(height: 24),
          _Ventas(onActualizar: _actualizar),
        ],
      ),
    );
  }

  Widget _accesos() {
    Widget a(
      String titulo,
      String desc,
      FaIconData icono,
      RutaAdmin ruta,
    ) => Expanded(
      child: TarjetaErp(
        onTap: () {
          if (!ref.read(rutaActualProvider.notifier).ir(ruta)) {
            ref
                .read(avisoProvider.notifier)
                .error('No tienes permiso para acceder a ${ruta.titulo}.');
          }
        },
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: Tk.primarioSutil,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Center(child: FaIcon(icono, size: 17, color: Tk.primario)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titulo,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    desc,
                    style: const TextStyle(fontSize: 13, color: Tk.textoSuave),
                  ),
                ],
              ),
            ),
            const FaIcon(
              FontAwesomeIcons.chevronRight,
              size: 12,
              color: Tk.textoSuave,
            ),
          ],
        ),
      ),
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          a(
            'Artículos',
            'Catálogo, precios y existencias',
            FontAwesomeIcons.box,
            RutaAdmin.articulos,
          ),
          const SizedBox(width: 16),
          a(
            'Clientes',
            'Fichas y ventas por cliente',
            FontAwesomeIcons.users,
            RutaAdmin.clientes,
          ),
          const SizedBox(width: 16),
          a(
            'Compras',
            'Órdenes y recepciones de mercadería',
            FontAwesomeIcons.cartShopping,
            RutaAdmin.compras,
          ),
        ],
      ),
    );
  }
}

class _Titulo extends StatelessWidget {
  const _Titulo(this.texto);
  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      texto,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: Tk.texto,
      ),
    ),
  );
}

// ---------------------------------------------------------------- atención

enum _EstadoTarjeta { cargando, sinDatos, ok, atencion }

class _Atencion extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = ref.watch(estadoAvisosProvider);

    final tarjetas = <(String, String, FaIconData, ContadorAviso, CategoriaAviso)>[
      (
        'Reposición',
        'artículos por debajo de su punto de reorden',
        FontAwesomeIcons.boxesStacked,
        e.reposicion,
        CategoriaAviso.reposicion,
      ),
      (
        'Compras por recibir',
        'compras abiertas con cantidades pendientes',
        FontAwesomeIcons.truckRampBox,
        e.compras,
        CategoriaAviso.compras,
      ),
      if (e.modulosWebActivos) ...[
        (
          'Pedidos web nuevos',
          'pedidos web pendientes de atención',
          FontAwesomeIcons.bagShopping,
          e.pedidosWeb,
          CategoriaAviso.pedidosWeb,
        ),
        (
          'Pedidos web por vencer',
          'pedidos web que vencen en las próximas 48 horas',
          FontAwesomeIcons.hourglassHalf,
          e.pedidosWebPorVencer,
          CategoriaAviso.pedidosWebPorVencer,
        ),
      ],
      if (e.cotizacionesAccesibles)
        (
          'Cotizaciones por vencer',
          'cotizaciones que vencen en las próximas $horasAnticipacionAvisos horas',
          FontAwesomeIcons.fileLines,
          e.cotizaciones,
          CategoriaAviso.cotizaciones,
        ),
    ];

    _EstadoTarjeta estado(ContadorAviso c) {
      if (c.total == null) {
        return c.cargando ? _EstadoTarjeta.cargando : _EstadoTarjeta.sinDatos;
      }
      return c.total! > 0 ? _EstadoTarjeta.atencion : _EstadoTarjeta.ok;
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < tarjetas.length; i++) ...[
            if (i > 0) const SizedBox(width: 16),
            Expanded(
              child: _tarjeta(
                context,
                ref,
                tarjetas[i].$1,
                tarjetas[i].$2,
                tarjetas[i].$3,
                tarjetas[i].$4,
                estado(tarjetas[i].$4),
                tarjetas[i].$5,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _tarjeta(
    BuildContext context,
    WidgetRef ref,
    String titulo,
    String desc,
    FaIconData icono,
    ContadorAviso c,
    _EstadoTarjeta est,
    CategoriaAviso cat,
  ) {
    final borde = switch (est) {
      _EstadoTarjeta.atencion => Tk.ambarOscuro,
      _EstadoTarjeta.ok => Tk.verde,
      _ => Tk.borde,
    };
    final colorCifra = est == _EstadoTarjeta.atencion
        ? Tk.ambarOscuro
        : (est == _EstadoTarjeta.ok ? Tk.texto : Tk.textoSuave);
    final valor = c.total != null ? '${c.total}' : (c.cargando ? '…' : '—');
    final pie = switch (est) {
      _EstadoTarjeta.atencion => (FontAwesomeIcons.circleExclamation, desc),
      _EstadoTarjeta.ok => (FontAwesomeIcons.circleCheck, 'Sin pendientes'),
      _EstadoTarjeta.sinDatos => (
        FontAwesomeIcons.triangleExclamation,
        'Dato no disponible',
      ),
      _EstadoTarjeta.cargando => (null as FaIconData?, 'Consultando…'),
    };
    return TarjetaErp(
      bordeIzq: borde,
      onTap: () => NotificacionesPanel.mostrar(context, inicial: cat),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              FaIcon(icono, size: 13, color: Tk.textoSuave),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  titulo,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Tk.textoSuave,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                valor,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  color: colorCifra,
                  height: 1.1,
                ),
              ),
              if (c.desactualizado && c.total != null)
                const Tooltip(
                  message: 'Dato desactualizado: no se pudo actualizar',
                  child: Text(
                    '*',
                    style: TextStyle(fontSize: 16, color: Tk.textoSuave),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              if (pie.$1 != null) ...[
                FaIcon(pie.$1!, size: 11, color: Tk.textoSuave),
                const SizedBox(width: 5),
              ],
              Expanded(
                child: Text(
                  pie.$2,
                  style: const TextStyle(fontSize: 13, color: Tk.textoSuave),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ ventas

class _Ventas extends ConsumerWidget {
  const _Ventas({required this.onActualizar});
  final VoidCallback onActualizar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(dashboardControllerProvider);
    final ctrl = ref.read(dashboardControllerProvider.notifier);
    final v = s.ventas;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            const Text(
              'Ventas del periodo',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<PeriodoVentas>(
                  showSelectedIcon: false,
                  style: SegmentedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    textStyle: const TextStyle(fontSize: 13),
                  ),
                  segments: [
                    for (final p in PeriodoVentas.values)
                      ButtonSegment(value: p, label: Text(p.etiqueta)),
                  ],
                  selected: {s.periodo},
                  onSelectionChanged: (x) => ctrl.cambiarPeriodo(x.first),
                ),
                OutlinedButton.icon(
                  onPressed: s.cargando ? null : onActualizar,
                  icon: s.cargando
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const FaIcon(FontAwesomeIcons.rotateRight, size: 13),
                  label: const Text('Actualizar'),
                ),
                OutlinedButton(
                  onPressed: () => ref
                      .read(rutaActualProvider.notifier)
                      .ir(RutaAdmin.reporteAnalisisVentas),
                  child: const Text('Ver análisis de ventas'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (v != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              '${s.periodo.etiqueta}: ${v.periodoActual.texto}. Se compara con ${v.periodoAnterior.texto}.${v.periodoActualEnCurso ? ' El periodo sigue en curso.' : ''}',
              style: const TextStyle(fontSize: 13, color: Tk.textoSuave),
            ),
          ),
        if (s.denegado)
          _alerta(
            'No tiene permiso para consultar las ventas.',
            Tk.ambarSutil,
            const Color(0xFF6B4800),
          ),
        if (s.error.isNotEmpty)
          _alerta(
            s.error,
            Tk.peligroSutil,
            const Color(0xFF7C1810),
            accion: TextButton(
              onPressed: s.cargando ? null : ctrl.cargar,
              child: const Text('Reintentar'),
            ),
          ),
        if (s.cargando && v == null && s.error.isEmpty && !s.denegado)
          Row(
            children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(width: 16),
                Expanded(
                  child: Container(
                    height: 112,
                    decoration: BoxDecoration(
                      color: Tk.superficie3,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ],
            ],
          ),
        if (v != null) ...[
          Opacity(
            opacity: s.cargando ? .6 : 1,
            child: Column(
              children: [
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _Indicador(
                          'Venta neta',
                          dineroL(v.actual.ventaNeta),
                          v.variaciones.ventaNeta,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _Indicador(
                          'Tickets de venta',
                          numeroFmt(v.actual.ticketsVenta),
                          v.variaciones.ticketsVenta,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _Indicador(
                          'Ticket promedio',
                          dineroL(v.actual.ticketPromedio),
                          v.variaciones.ticketPromedio,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 2, child: _Tendencia(v)),
                      const SizedBox(width: 16),
                      Expanded(child: _Departamentos(v)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (s.actualizado != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                'Actualizado a las ${s.actualizado!.hour.toString().padLeft(2, '0')}:${s.actualizado!.minute.toString().padLeft(2, '0')}. Venta neta: ventas menos devoluciones, sobre el precio registrado.',
                style: const TextStyle(fontSize: 13, color: Tk.textoSuave),
              ),
            ),
        ],
      ],
    );
  }

  Widget _alerta(String t, Color fondo, Color texto, {Widget? accion}) =>
      Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: fondo,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(t, style: TextStyle(color: texto)),
            ),
            ?accion,
          ],
        ),
      );
}

class _Indicador extends StatelessWidget {
  const _Indicador(this.titulo, this.valor, this.variacion);
  final String titulo, valor;
  final double? variacion;

  @override
  Widget build(BuildContext context) {
    final sentido = variacion == null || variacion == 0
        ? 0
        : (variacion! > 0 ? 1 : -1);
    final color = sentido > 0
        ? Tk.verde
        : (sentido < 0 ? Tk.peligro : Tk.textoSuave);
    final icono = sentido > 0
        ? FontAwesomeIcons.arrowTrendUp
        : (sentido < 0
              ? FontAwesomeIcons.arrowTrendDown
              : FontAwesomeIcons.minus);
    return TarjetaErp(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Tk.textoSuave,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            valor,
            style: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w700,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              FaIcon(icono, size: 12, color: color),
              const SizedBox(width: 5),
              Text(
                variacionFmt(variacion),
                style: TextStyle(fontSize: 13, color: color),
              ),
              const SizedBox(width: 5),
              const Flexible(
                child: Text(
                  'vs periodo anterior',
                  style: TextStyle(fontSize: 13, color: Tk.textoSuave),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Tendencia extends StatelessWidget {
  const _Tendencia(this.v);
  final DashboardVentas v;

  @override
  Widget build(BuildContext context) {
    final hay = v.serieActual.length >= 2;
    return TarjetaErp(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Tendencia de venta neta por día',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          if (hay) ...[
            GraficoTendencia(actual: v.serieActual, anterior: v.serieAnterior),
            const SizedBox(height: 4),
            const Row(
              children: [
                _Leyenda(Tk.primario, 'Periodo actual'),
                SizedBox(width: 16),
                _Leyenda(Tk.borde, 'Periodo anterior'),
              ],
            ),
          ] else
            const Text(
              'La tendencia necesita al menos dos días de datos. Elija "Últimos 7 días" o "Este mes".',
              style: TextStyle(fontSize: 13, color: Tk.textoSuave),
            ),
        ],
      ),
    );
  }
}

class _Leyenda extends StatelessWidget {
  const _Leyenda(this.color, this.texto);
  final Color color;
  final String texto;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 18,
        height: 3,
        margin: const EdgeInsets.only(right: 4),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      Text(texto, style: const TextStyle(fontSize: 13, color: Tk.textoSuave)),
    ],
  );
}

class _Departamentos extends StatelessWidget {
  const _Departamentos(this.v);
  final DashboardVentas v;

  @override
  Widget build(BuildContext context) {
    final positivos = v.departamentos
        .map((d) => d.ventaNeta)
        .where((x) => x > 0);
    final max = positivos.isEmpty
        ? 1.0
        : positivos.reduce((a, b) => a > b ? a : b);
    double frac(double x) => x <= 0 ? .02 : (x / max).clamp(.02, 1.0);
    return TarjetaErp(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Ventas por departamento',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          if (v.departamentos.isEmpty)
            const Text(
              'Sin datos en el periodo.',
              style: TextStyle(fontSize: 13, color: Tk.textoSuave),
            ),
          for (final d in v.departamentos)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          d.nombre,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: d.esOtros ? Tk.textoSuave : null,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        dineroL(d.ventaNeta),
                        style: const TextStyle(fontSize: 13),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Stack(
                      children: [
                        Container(height: 8, color: Tk.superficie3),
                        FractionallySizedBox(
                          widthFactor: frac(d.ventaNeta),
                          child: Container(
                            height: 8,
                            color: d.ventaNeta < 0
                                ? Tk.peligro
                                : (d.esOtros ? Tk.borde : Tk.primario),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
