import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

/// Prepara la ventana de escritorio: sin marco nativo (la app dibuja su [BarraTitulo]),
/// tamaño mínimo y arranque maximizado.
Future<void> iniciarVentana({
  required String titulo,
  Size minimo = const Size(1100, 680),
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  await windowManager.ensureInitialized();
  await windowManager.waitUntilReadyToShow(
    WindowOptions(
      minimumSize: minimo,
      title: titulo,
      titleBarStyle: TitleBarStyle.hidden,
    ),
    () async {
      await windowManager.show();
      await windowManager.maximize();
      await windowManager.focus();
    },
  );
}
