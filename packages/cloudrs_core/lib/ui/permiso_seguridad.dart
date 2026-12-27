import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Modo seguridad: mientras está [activo] el control NO ejecuta su acción normal y el
/// clic DERECHO abre el panel de niveles de su permiso (mismo estándar que la web).
class PermisoSeguridad extends StatelessWidget {
  const PermisoSeguridad({
    super.key,
    required this.activo,
    required this.onConfigurar,
    required this.child,
  });

  final bool activo;
  final VoidCallback? onConfigurar;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!activo || onConfigurar == null) return child;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onSecondaryTap: onConfigurar,
      child: MouseRegion(
        cursor: SystemMouseCursors.help,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Tk.peligro, width: 2),
          ),
          child: AbsorbPointer(child: child),
        ),
      ),
    );
  }
}
