import 'package:flutter/material.dart';

import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/utils/money.dart';
import 'package:cloudrs_core/ui/permiso_seguridad.dart';

/// Panel derecho: resumen de venta + botón Cobrar.
class TotalsPanel extends StatelessWidget {
  const TotalsPanel({
    super.key,
    required this.subtotal,
    required this.impuesto,
    required this.total,
    required this.modoDevolucion,
    required this.cobrarHabilitado,
    required this.cobrarTooltip,
    required this.onCobrar,
    this.mensajeAbajo,
    this.alertas = const [],
    this.modoSeguridad = false,
    this.configurarCobrar,
  });

  final double subtotal, impuesto, total;
  final bool modoDevolucion;
  final bool cobrarHabilitado;
  final String cobrarTooltip;
  final VoidCallback onCobrar;
  final String? mensajeAbajo;
  final List<Widget> alertas;
  final bool modoSeguridad;
  final VoidCallback? configurarCobrar;

  @override
  Widget build(BuildContext context) {
    final rojo = modoDevolucion;
    Color c(Color normal) => rojo ? Tk.bootstrapDanger : normal;

    Widget fila(String l, double v, {bool total = false}) => Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(l,
                style: TextStyle(
                  color: c(total ? Tk.texto : Tk.textoSuave),
                  fontWeight: total ? FontWeight.w900 : FontWeight.w600,
                  fontSize: 16,
                )),
            Text(formatoMoneda(v),
                style: TextStyle(
                  color: c(total ? Tk.acento : Tk.texto),
                  fontWeight: total ? FontWeight.w900 : FontWeight.w800,
                  fontSize: total ? 27.2 : 18.4,
                )),
          ],
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Tk.bordeSuave),
            boxShadow: Tk.sombra1,
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14.4, vertical: 13.6),
                decoration: const BoxDecoration(
                  color: Tk.primarioSutil,
                  border: Border(bottom: BorderSide(color: Tk.primarioSutil2)),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Resumen de Venta',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16.8, color: Tk.primarioActivo)),
                    Opacity(opacity: .8, child: Text('Totales', style: TextStyle(fontSize: 12.8, color: Tk.primarioActivo))),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14.4, vertical: 13.6),
                child: Column(
                  children: [
                    fila('Subtotal', subtotal),
                    const SizedBox(height: 8),
                    fila('IMP', impuesto),
                    const Padding(padding: EdgeInsets.symmetric(vertical: 4), child: Divider(height: 1, color: Tk.bordeSuave)),
                    const SizedBox(height: 4),
                    fila('Total', total, total: true),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        PermisoSeguridad(
          activo: modoSeguridad,
          onConfigurar: configurarCobrar,
          child: _PayButton(
          texto: 'Cobrar',
          fontSize: 20,
          padding: 16,
          colores: const [Tk.verde, Tk.verde],
          sombra: Tk.verde,
          habilitado: cobrarHabilitado || modoSeguridad,
          tooltip: cobrarTooltip,
          onTap: onCobrar,
        )),
        ...alertas,
        if (mensajeAbajo != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(mensajeAbajo!, style: const TextStyle(color: Tk.bootstrapDanger, fontSize: 14)),
          ),
      ],
    );
  }
}

class _PayButton extends StatelessWidget {
  const _PayButton({
    required this.texto,
    required this.fontSize,
    required this.padding,
    required this.colores,
    required this.sombra,
    required this.habilitado,
    required this.tooltip,
    required this.onTap,
  });
  final String texto, tooltip;
  final double fontSize, padding;
  final List<Color> colores;
  final Color sombra;
  final bool habilitado;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Opacity(
        opacity: habilitado ? 1 : .5,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colores),
            boxShadow: [BoxShadow(color: const Color(0xFF12263F).withValues(alpha: .12), blurRadius: 14, offset: const Offset(0, 4))],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              hoverColor: Colors.black.withValues(alpha: .08),
              onTap: habilitado ? onTap : null,
              child: Padding(
                padding: EdgeInsets.all(padding),
                child: Center(
                  child: Text(texto,
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: fontSize)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
