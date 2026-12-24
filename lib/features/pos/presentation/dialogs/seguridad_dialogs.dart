import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../auth/auth_controller.dart';
import '../../application/notificaciones.dart';
import '../../application/pos_controller.dart';
import '../../domain/permisos_pos.dart';
import 'pos_dialog.dart';

/// Módulo del catálogo de seguridad según el prefijo del código (`POS_PANEL_MODULO_POR_PREFIJO`).
String moduloDePermiso(String codigo) => switch (codigo.split('.').first) {
      'cotizaciones' => 'Cotizaciones',
      'credito' => 'Credito',
      _ => 'pos',
    };

/// Panel de niveles (0-5) de un permiso (`app-permiso-niveles-panel`).
/// Antes de abrirlo se revalida `seguridad.administrar`: si se perdió, se sale del modo seguridad.
Future<void> mostrarPanelPermiso(BuildContext context, WidgetRef ref, String codigo, String titulo) async {
  final auth = ref.read(authControllerProvider.notifier);
  if (!ref.read(authControllerProvider).tiene(PermisosPos.seguridadAdministrar)) {
    ref.read(posControllerProvider.notifier).cerrarModoSeguridad();
    unawaited(auth.refrescarPermisos());
    ref.read(avisoProvider.notifier).error('Ya no tienes permiso para configurar la seguridad.');
    return;
  }
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PanelPermisoDialog(codigo: codigo, titulo: titulo),
  );
}

/// F5 representa tres permisos de caja: se elige cuál configurar.
Future<void> mostrarChooserCaja(BuildContext context, WidgetRef ref) async {
  const opciones = [
    (PermisosPos.cajaAbrir, 'Abrir caja'),
    (PermisosPos.cajaCerrar, 'Cerrar caja'),
    (PermisosPos.cajaGenerarZ, 'Generar Z (cerrar lote)'),
  ];
  final elegido = await showDialog<(String, String)>(
    context: context,
    builder: (ctx) => PosDialog(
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

class _PanelPermisoDialog extends ConsumerStatefulWidget {
  const _PanelPermisoDialog({required this.codigo, required this.titulo});
  final String codigo, titulo;

  @override
  ConsumerState<_PanelPermisoDialog> createState() => _PanelPermisoDialogState();
}

class _PanelPermisoDialogState extends ConsumerState<_PanelPermisoDialog> {
  final _seleccion = <int>{};
  bool _cargando = true, _guardando = false, _cargaExitosa = false, _noRegistrado = false;
  String _error = '';

  bool get _obligatorio0 => widget.codigo == 'administrador.acceder';

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  /// Un 403 indica que `seguridad.administrar` ya no está vigente: se sale del modo y se cierra.
  bool _expulsarSiPerdioPermiso(ApiException e) {
    if (e.statusCode != 403) return false;
    ref.read(posControllerProvider.notifier).cerrarModoSeguridad();
    ref.read(authControllerProvider.notifier).refrescarPermisos();
    if (mounted) Navigator.of(context).pop();
    return true;
  }

  Future<void> _cargar() async {
    final repo = ref.read(posRepositoryProvider);
    setState(() {
      _cargando = true;
      _error = '';
      _noRegistrado = false;
      _cargaExitosa = false;
      _seleccion.clear();
    });
    try {
      // Contrato: el código exacto debe existir en el catálogo del módulo antes de tocar /niveles.
      final catalogo = await repo.catalogoPermisos(moduloDePermiso(widget.codigo));
      if (!catalogo.contains(widget.codigo)) {
        if (mounted) setState(() => _noRegistrado = true);
        return;
      }
      final niveles = await repo.nivelesDePermiso(widget.codigo);
      if (!mounted) return;
      _seleccion.addAll(niveles);
      if (_obligatorio0) _seleccion.add(0);
      _cargaExitosa = true;
    } on ApiException catch (e) {
      if (_expulsarSiPerdioPermiso(e)) return;
      if (mounted) _error = e.message;
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _guardar() async {
    if (_guardando || !_cargaExitosa || _noRegistrado) return;
    if (!ref.read(authControllerProvider).tiene(PermisosPos.seguridadAdministrar)) {
      ref.read(posControllerProvider.notifier).cerrarModoSeguridad();
      Navigator.of(context).pop();
      return;
    }
    final repo = ref.read(posRepositoryProvider);
    setState(() {
      _guardando = true;
      _error = '';
    });
    try {
      await repo.guardarNivelesDePermiso(widget.codigo, _seleccion.toList()..sort());
      ref.read(avisoProvider.notifier).exito('Permisos actualizados correctamente.');
      await ref.read(authControllerProvider.notifier).refrescarPermisos();
      if (mounted) Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (_expulsarSiPerdioPermiso(e)) return;
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PosDialog(
      titulo: 'Permiso: ${widget.titulo}',
      ancho: 460,
      onCerrar: _guardando ? null : () => Navigator.of(context).pop(),
      footer: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        if (_error.isNotEmpty) ...[
          BtnSecundario('Reintentar', onPressed: _cargando ? null : _cargar),
          const SizedBox(width: 8),
        ],
        BtnSecundario('Cancelar', onPressed: _guardando ? null : () => Navigator.of(context).pop()),
        if (!_noRegistrado) ...[
          const SizedBox(width: 8),
          FilledButton(
            onPressed: _guardando || !_cargaExitosa ? null : _guardar,
            child: Text(_guardando ? 'Guardando...' : 'Guardar'),
          ),
        ],
      ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Código: ${widget.codigo}', style: const TextStyle(fontSize: 13, color: Tk.textoSuave, fontFamily: 'Consolas')),
        const SizedBox(height: 12),
        if (_cargando)
          const Padding(padding: EdgeInsets.all(12), child: Center(child: Text('Cargando...')))
        else ...[
          if (_noRegistrado)
            _aviso('Este permiso está pendiente de configuración en el servidor.', const Color(0xFFFDF3DC), const Color(0xFF6B4800)),
          if (_error.isNotEmpty) _aviso(_error, const Color(0xFFFDECEA), const Color(0xFF7C1810)),
          if (!_noRegistrado)
            for (final n in const [0, 1, 2, 3, 4, 5])
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _seleccion.contains(n),
                title: Text(n == 0 && _obligatorio0 ? 'Nivel $n (obligatorio)' : 'Nivel $n'),
                onChanged: (!_cargaExitosa || (_obligatorio0 && n == 0))
                    ? null
                    : (v) => setState(() => v == true ? _seleccion.add(n) : _seleccion.remove(n)),
              ),
        ],
      ]),
    );
  }

  Widget _aviso(String t, Color fondo, Color texto) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(6)),
        child: Text(t, style: TextStyle(color: texto, fontSize: 13)),
      );
}
