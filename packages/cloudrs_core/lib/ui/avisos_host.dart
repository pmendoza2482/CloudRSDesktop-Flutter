import 'package:flutter/material.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cloudrs_core/ui/notificaciones.dart';

/// Muestra los avisos (toasts) del [avisoProvider] como SnackBars arriba a la derecha.
class AvisosHost extends ConsumerWidget {
  const AvisosHost({
    super.key,
    required this.child,
    required this.messengerKey,
  });
  final Widget child;
  final GlobalKey<ScaffoldMessengerState> messengerKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<Aviso?>(avisoProvider, (_, aviso) {
      if (aviso == null) return;
      final color = switch (aviso.nivel) {
        NivelAviso.exito => const Color(0xFF1E7B4F),
        NivelAviso.advertencia => const Color(0xFF9A6700),
        NivelAviso.error => const Color(0xFFB42318),
        NivelAviso.info => Tk.info,
      };
      final m = messengerKey.currentState;
      m
        ?..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              aviso.texto,
              style: const TextStyle(color: Colors.white),
            ),
            backgroundColor: color,
            behavior: SnackBarBehavior.floating,
            width: 420,
            duration: Duration(
              seconds: aviso.nivel == NivelAviso.error ? 6 : 4,
            ),
          ),
        );
    });
    return child;
  }
}

/// Diálogo de confirmación (`ConfirmationService` del POS web).
Future<bool> confirmarDialogo(
  BuildContext context, {
  required String titulo,
  required String mensaje,
  String confirmar = 'Aceptar',
  String cancelar = 'Cancelar',
  bool advertencia = false,
}) async {
  final r = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      title: Text(
        titulo,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Text(mensaje),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(cancelar),
        ),
        FilledButton(
          style: advertencia
              ? FilledButton.styleFrom(backgroundColor: const Color(0xFF9A6700))
              : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmar),
        ),
      ],
    ),
  );
  return r ?? false;
}
