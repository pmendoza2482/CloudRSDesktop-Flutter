import 'package:cloudrs_core/auth/auth_controller.dart';
import 'package:cloudrs_core/ui/ventana.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'features/shell/permisos_admin.dart';

Future<void> main() async {
  await iniciarVentana(titulo: 'CloudRS Administrador');
  runApp(
    ProviderScope(
      overrides: [
        accesoModuloProvider.overrideWithValue(
          const AccesoModulo(
            permiso: PermisosAdmin.acceder,
            nombre: 'el Administrador',
          ),
        ),
      ],
      child: const CloudRsAdminApp(),
    ),
  );
}
