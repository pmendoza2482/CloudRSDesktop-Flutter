import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../theme/app_theme.dart';

/// Marco común de los modales (`.modal-content border border-primary`).
class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    required this.titulo,
    required this.child,
    this.footer,
    this.ancho = 640,
    this.altoMax,
    this.onCerrar,
    this.bordePrimario = true,
  });

  final String titulo;
  final Widget child;
  final Widget? footer;
  final double ancho;
  final double? altoMax;
  final VoidCallback? onCerrar;
  final bool bordePrimario;

  @override
  Widget build(BuildContext context) {
    final alto = altoMax ?? MediaQuery.sizeOf(context).height * .8;
    return Dialog(
      backgroundColor: Colors.white,
      elevation: 12,
      shadowColor: const Color(0xFF12263F),
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: bordePrimario ? Tk.bordeSuave : Tk.borde),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: ancho, maxHeight: alto),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      titulo,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    icon: const FaIcon(FontAwesomeIcons.xmark, size: 14),
                    onPressed: onCerrar ?? () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: Tk.bordeSuave),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: child,
              ),
            ),
            if (footer != null) ...[
              const Divider(height: 1, color: Tk.bordeSuave),
              Padding(padding: const EdgeInsets.all(12), child: footer),
            ],
          ],
        ),
      ),
    );
  }
}

/// Botón con el estilo `btn btn-outline-secondary` de Bootstrap.
class BtnSecundario extends StatelessWidget {
  const BtnSecundario(this.texto, {super.key, this.onPressed, this.icono});
  final String texto;
  final VoidCallback? onPressed;
  final FaIconData? icono;

  @override
  Widget build(BuildContext context) {
    final estilo = OutlinedButton.styleFrom(
      foregroundColor: const Color(0xFF667286),
      side: const BorderSide(color: Color(0xFF667286)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    );
    // Sin icono NO se usa `.icon`: reservaría el hueco del icono y ensancharía el botón.
    if (icono == null)
      return OutlinedButton(
        onPressed: onPressed,
        style: estilo,
        child: Text(texto),
      );
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: FaIcon(icono, size: 14),
      label: Text(texto),
      style: estilo,
    );
  }
}
