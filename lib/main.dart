import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await windowManager.ensureInitialized();
  await windowManager.waitUntilReadyToShow(
    const WindowOptions(
      minimumSize: Size(1100, 680),
      title: 'CloudRS POS',
      titleBarStyle: TitleBarStyle.hidden,
    ),
    () async {
      // Arranca a pantalla completa (maximizada, con la barra de título propia).
      await windowManager.show();
      await windowManager.maximize();
      await windowManager.focus();
    },
  );
  runApp(const ProviderScope(child: CloudRsApp()));
}
