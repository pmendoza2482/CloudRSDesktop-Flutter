import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/permiso_seguridad.dart';

/// Un botón de la barra inferior (`.action` del POS web).
class AccionPos {
  const AccionPos({
    required this.texto,
    required this.onTap,
    this.hint,
    this.icono,
    this.habilitada = true,
    this.tooltip = '',
    this.activa = false,
    this.configurar,
  });

  final String texto;
  final String? hint; // "F2"…
  final FaIconData? icono; // alternativa al hint
  final bool habilitada;
  final bool activa;
  final String tooltip;
  final VoidCallback onTap;

  /// Modo seguridad: abre el panel de niveles del permiso de este botón (null = no configurable).
  final VoidCallback? configurar;
}

class ActionsBar extends StatelessWidget {
  const ActionsBar({super.key, required this.acciones, this.modoSeguridad = false});
  final List<AccionPos> acciones;
  final bool modoSeguridad;

  static const _columnas = 6;

  @override
  Widget build(BuildContext context) {
    // Grid de 6 columnas con 0.5rem (8px) de separación, como `.actions` en el SCSS.
    return LayoutBuilder(builder: (context, c) {
      const gap = 8.0;
      final ancho = (c.maxWidth - gap * (_columnas - 1)) / _columnas;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final a in acciones)
            SizedBox(
              width: ancho,
              child: PermisoSeguridad(activo: modoSeguridad, onConfigurar: a.configurar, child: _Accion(a, modoSeguridad: modoSeguridad)),
            ),
        ],
      );
    });
  }
}

class _Accion extends StatelessWidget {
  const _Accion(this.a, {this.modoSeguridad = false});
  final AccionPos a;
  final bool modoSeguridad;

  @override
  Widget build(BuildContext context) {
    // En modo seguridad los botones configurables se ven activos aunque falte el permiso.
    final habilitada = a.habilitada || (modoSeguridad && a.configurar != null);
    final borde = a.activa ? Tk.ambar : Tk.borde;
    return Tooltip(
      message: a.tooltip,
      child: Opacity(
        opacity: habilitada ? 1 : .5,
        child: Material(
          color: a.activa ? Tk.ambarSutil : Colors.white,
          elevation: 0.5,
          shadowColor: const Color(0xFF12263F),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
            side: BorderSide(color: borde),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(6),
            hoverColor: Tk.superficie2,
            onTap: habilitada ? a.onTap : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  if (a.hint != null)
                    Text(a.hint!, style: const TextStyle(color: Tk.hint, fontSize: 12.8))
                  else if (a.icono != null)
                    FaIcon(a.icono, size: 13, color: Tk.primario),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      a.texto,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: a.activa ? Tk.ambarOscuro : Tk.texto,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
