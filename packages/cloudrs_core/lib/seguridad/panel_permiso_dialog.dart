import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_controller.dart';
import '../network/api_exception.dart';
import '../theme/app_theme.dart';
import '../ui/dialogo.dart';
import '../ui/notificaciones.dart';
import 'seguridad_repository.dart';

const permisoSeguridadAdministrar = 'seguridad.administrar';

/// Panel de niveles (0-5) de un permiso (`app-permiso-niveles-panel`).
///
/// Antes de abrirlo se revalida `seguridad.administrar`: si se perdió, se invoca
/// [alPerderPermiso] (la app sale del modo seguridad) y se refrescan los permisos.
/// Con [modulo] se verifica primero que el código exista en el catálogo de ese módulo.
Future<void> mostrarPanelNiveles(
  BuildContext context,
  WidgetRef ref, {
  required String codigo,
  required String titulo,
  required VoidCallback alPerderPermiso,
  String? modulo,
}) async {
  final auth = ref.read(authControllerProvider.notifier);
  if (!ref.read(authControllerProvider).tiene(permisoSeguridadAdministrar)) {
    alPerderPermiso();
    unawaited(auth.refrescarPermisos());
    ref
        .read(avisoProvider.notifier)
        .error('Ya no tienes permiso para configurar la seguridad.');
    return;
  }
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PanelPermisoDialog(
      codigo: codigo,
      titulo: titulo,
      modulo: modulo,
      alPerderPermiso: alPerderPermiso,
    ),
  );
}

class _PanelPermisoDialog extends ConsumerStatefulWidget {
  const _PanelPermisoDialog({
    required this.codigo,
    required this.titulo,
    required this.alPerderPermiso,
    this.modulo,
  });
  final String codigo, titulo;
  final String? modulo;
  final VoidCallback alPerderPermiso;

  @override
  ConsumerState<_PanelPermisoDialog> createState() =>
      _PanelPermisoDialogState();
}

class _PanelPermisoDialogState extends ConsumerState<_PanelPermisoDialog> {
  final _seleccion = <int>{};
  bool _cargando = true,
      _guardando = false,
      _cargaExitosa = false,
      _noRegistrado = false;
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
    widget.alPerderPermiso();
    ref.read(authControllerProvider.notifier).refrescarPermisos();
    if (mounted) Navigator.of(context).pop();
    return true;
  }

  Future<void> _cargar() async {
    final repo = ref.read(seguridadRepositoryProvider);
    setState(() {
      _cargando = true;
      _error = '';
      _noRegistrado = false;
      _cargaExitosa = false;
      _seleccion.clear();
    });
    try {
      if (widget.modulo != null) {
        // Contrato: el código exacto debe existir en el catálogo del módulo antes de tocar /niveles.
        final catalogo = await repo.catalogoPermisos(widget.modulo!);
        if (!catalogo.contains(widget.codigo)) {
          if (mounted) setState(() => _noRegistrado = true);
          return;
        }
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
    if (!ref.read(authControllerProvider).tiene(permisoSeguridadAdministrar)) {
      widget.alPerderPermiso();
      Navigator.of(context).pop();
      return;
    }
    final repo = ref.read(seguridadRepositoryProvider);
    setState(() {
      _guardando = true;
      _error = '';
    });
    try {
      await repo.guardarNivelesDePermiso(
        widget.codigo,
        _seleccion.toList()..sort(),
      );
      ref
          .read(avisoProvider.notifier)
          .exito('Permisos actualizados correctamente.');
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
    return AppDialog(
      titulo: 'Permiso: ${widget.titulo}',
      ancho: 460,
      onCerrar: _guardando ? null : () => Navigator.of(context).pop(),
      footer: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (_error.isNotEmpty) ...[
            BtnSecundario('Reintentar', onPressed: _cargando ? null : _cargar),
            const SizedBox(width: 8),
          ],
          BtnSecundario(
            'Cancelar',
            onPressed: _guardando ? null : () => Navigator.of(context).pop(),
          ),
          if (!_noRegistrado) ...[
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _guardando || !_cargaExitosa ? null : _guardar,
              child: Text(_guardando ? 'Guardando...' : 'Guardar'),
            ),
          ],
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Código: ${widget.codigo}',
            style: const TextStyle(
              fontSize: 13,
              color: Tk.textoSuave,
              fontFamily: 'Consolas',
            ),
          ),
          const SizedBox(height: 12),
          if (_cargando)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: Text('Cargando...')),
            )
          else ...[
            if (_noRegistrado)
              _aviso(
                'Este permiso está pendiente de configuración en el servidor.',
                const Color(0xFFFDF3DC),
                const Color(0xFF6B4800),
              ),
            if (_error.isNotEmpty)
              _aviso(_error, const Color(0xFFFDECEA), const Color(0xFF7C1810)),
            if (!_noRegistrado)
              for (final n in const [0, 1, 2, 3, 4, 5])
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _seleccion.contains(n),
                  title: Text(
                    n == 0 && _obligatorio0
                        ? 'Nivel $n (obligatorio)'
                        : 'Nivel $n',
                  ),
                  onChanged: (!_cargaExitosa || (_obligatorio0 && n == 0))
                      ? null
                      : (v) => setState(
                          () => v == true
                              ? _seleccion.add(n)
                              : _seleccion.remove(n),
                        ),
                ),
          ],
        ],
      ),
    );
  }

  Widget _aviso(String t, Color fondo, Color texto) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: fondo,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(t, style: TextStyle(color: texto, fontSize: 13)),
  );
}
