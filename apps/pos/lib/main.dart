import 'package:cloudrs_core/auth/auth_controller.dart';
import 'package:cloudrs_core/ui/ventana.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';

Future<void> main() async {
  await iniciarVentana(titulo: 'CloudRS POS');
  runApp(ProviderScope(
    overrides: [
      accesoModuloProvider.overrideWithValue(const AccesoModulo(permiso: 'pos.acceder', nombre: 'el POS')),
    ],
    child: const CloudRsApp(),
  ));
}
