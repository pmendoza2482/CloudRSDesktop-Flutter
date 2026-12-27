import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cloudrs_core/providers.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/avisos_host.dart';
import 'package:cloudrs_core/ui/barra_titulo.dart';
import 'package:cloudrs_core/ui/navigator_key.dart';
import 'package:cloudrs_core/auth/auth_controller.dart';
import 'package:cloudrs_core/auth/login_page.dart';
import 'features/pos/presentation/pos_page.dart';
import 'package:cloudrs_core/setup/setup_page.dart';

final _messengerKey = GlobalKey<ScaffoldMessengerState>();

class CloudRsApp extends ConsumerWidget {
  const CloudRsApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'CloudRS POS',
      debugShowCheckedModeBanner: false,
      theme: construirTema(),
      navigatorKey: navigatorKey,
      scaffoldMessengerKey: _messengerKey,
      builder: (context, child) => Column(children: [
        const BarraTitulo(titulo: 'CloudRS POS'),
        Expanded(child: AvisosHost(messengerKey: _messengerKey, child: child!)),
      ]),
      home: const _Raiz(),
    );
  }
}

/// Decide la pantalla: configuración de instalación → login → POS.
class _Raiz extends ConsumerWidget {
  const _Raiz();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(appConfigProvider);
    return config.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(body: Center(child: Text('No se pudo leer la configuración: $e'))),
      data: (c) {
        if (!c.completa) return const SetupPage();
        final auth = ref.watch(authControllerProvider);
        return auth.autenticado ? const PosPage() : LoginPage(subtitulo: 'Punto de venta · Caja ${c.terminalNumero}', setupPedirTerminal: true);
      },
    );
  }
}
