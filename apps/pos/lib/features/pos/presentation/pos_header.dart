import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/utils/money.dart';

class PosHeader extends StatelessWidget {
  const PosHeader({
    super.key,
    required this.titulo,
    required this.tienda,
    required this.usuario,
    required this.terminalNumero,
    required this.ahorro,
    required this.modoDevolucion,
    required this.onMenu,
    this.onModoSeguridad,
    this.modoSeguridadActivo = false,
  });

  final String titulo;
  final String tienda;
  final String usuario;
  final int terminalNumero;
  final double ahorro;
  final bool modoDevolucion;
  final VoidCallback onMenu;
  final VoidCallback? onModoSeguridad;
  final bool modoSeguridadActivo;

  @override
  Widget build(BuildContext context) {
    const blanco = TextStyle(color: Colors.white);
    final divisor = Container(width: 1, height: 18, color: Tk.navLinea);
    return Container(
      color: Tk.header,
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          _IconoHeader(icono: FontAwesomeIcons.bars, tooltip: 'Menú', onTap: onMenu),
          const SizedBox(width: 12),
          const Text('CLOUDRS',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 18.4, letterSpacing: .3)),
          const SizedBox(width: 8),
          divisor,
          const SizedBox(width: 8),
          Text(titulo, style: blanco.copyWith(fontWeight: FontWeight.w600, letterSpacing: .3)),
          const SizedBox(width: 8),
          divisor,
          const SizedBox(width: 8),
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 260),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tienda, overflow: TextOverflow.ellipsis, style: blanco.copyWith(fontSize: 13, height: 1.1, color: Tk.navTexto)),
                  Text(usuario, overflow: TextOverflow.ellipsis, style: blanco.copyWith(fontSize: 13, height: 1.1, color: Tk.navTexto)),
                ],
              ),
            ),
          ),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('Ahorros : ${formatoMoneda(ahorro)}', style: blanco.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(width: 16),
                if (modoDevolucion) ...[
                  Tooltip(
                    message: 'Modo devolución activo',
                    child: const FaIcon(FontAwesomeIcons.rotateLeft, size: 16, color: Tk.peligro),
                  ),
                  const SizedBox(width: 16),
                ],
                divisor,
                const SizedBox(width: 16),
                const FaIcon(FontAwesomeIcons.desktop, size: 14, color: Colors.white),
                const SizedBox(width: 4),
                Text('$terminalNumero', style: blanco.copyWith(fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          // Grupo pegado al borde derecho del header.
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (onModoSeguridad != null) ...[
                _IconoHeader(
                  icono: FontAwesomeIcons.shieldHalved,
                  tooltip: 'Modo seguridad',
                  activo: modoSeguridadActivo,
                  onTap: onModoSeguridad!,
                ),
                const SizedBox(width: 4),
              ],
              const _IconoHeader(icono: FontAwesomeIcons.user, tooltip: 'Usuario'),
            ],
          ),
        ],
      ),
    );
  }
}

class _IconoHeader extends StatelessWidget {
  const _IconoHeader({required this.icono, required this.tooltip, this.onTap, this.activo = false});
  final FaIconData icono;
  final String tooltip;
  final VoidCallback? onTap;
  final bool activo;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: activo ? Colors.white : Tk.navHover,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onTap,
          child: SizedBox(
            width: 34,
            height: 34,
            child: Center(
              child: FaIcon(icono, size: 15, color: activo ? Tk.primario : Tk.navTexto),
            ),
          ),
        ),
      ),
    );
  }
}
