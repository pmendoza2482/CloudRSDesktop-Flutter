import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cloudrs_core/seguridad/panel_permiso_dialog.dart';
import '../../application/pos_controller.dart';
import '../../domain/permisos_pos.dart';
import 'package:cloudrs_core/ui/dialogo.dart';

/// Módulo del catálogo de seguridad según el prefijo del código (`POS_PANEL_MODULO_POR_PREFIJO`).
String moduloDePermiso(String codigo) => switch (codigo.split('.').first) {
      'cotizaciones' => 'Cotizaciones',
      'credito' => 'Credito',
      _ => 'pos',
    };

/// Panel de niveles (0-5) de un permiso. Si se pierde `seguridad.administrar` se sale del modo seguridad.
Future<void> mostrarPanelPermiso(BuildContext context, WidgetRef ref, String codigo, String titulo) =>
    mostrarPanelNiveles(
      context,
      ref,
      codigo: codigo,
      titulo: titulo,
      modulo: moduloDePermiso(codigo),
      alPerderPermiso: ref.read(posControllerProvider.notifier).cerrarModoSeguridad,
    );

/// F5 representa tres permisos de caja: se elige cuál configurar.
Future<void> mostrarChooserCaja(BuildContext context, WidgetRef ref) async {
  const opciones = [
    (PermisosPos.cajaAbrir, 'Abrir caja'),
    (PermisosPos.cajaCerrar, 'Cerrar caja'),
    (PermisosPos.cajaGenerarZ, 'Generar Z (cerrar lote)'),
  ];
  final elegido = await showDialog<(String, String)>(
    context: context,
    builder: (ctx) => AppDialog(
      titulo: 'Abrir/Cerrar: ¿qué permiso deseas configurar?',
      ancho: 520,
      footer: Align(
        alignment: Alignment.centerRight,
        child: BtnSecundario('Cancelar', onPressed: () => Navigator.of(ctx).pop()),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final o in opciones)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop(o),
              child: Text('${o.$2} (${o.$1})'),
            ),
          ),
      ]),
    ),
  );
  if (elegido != null && context.mounted) await mostrarPanelPermiso(context, ref, elegido.$1, elegido.$2);
}
