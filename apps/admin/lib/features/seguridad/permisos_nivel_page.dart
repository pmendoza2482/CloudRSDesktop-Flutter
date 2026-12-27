import 'package:cloudrs_core/auth/auth_controller.dart';
import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/avisos_host.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../../data/seguridad_admin_repository.dart';
import '../../ui/admin_ui.dart';
import '../shell/permisos_admin.dart';
import '../shell/rutas_admin.dart';
import '../shell/shell_state.dart';

/// En el nivel 0 estos dos códigos siempre quedan marcados y no son editables.
const _nivel0Obligatorios = {
  PermisosAdmin.acceder,
  PermisosAdmin.seguridadAdministrar,
};

/// `SeguridadPermisosNivelComponent`: permisos compartidos por todos los usuarios de un nivel.
class PermisosNivelPage extends ConsumerStatefulWidget {
  const PermisosNivelPage({super.key});

  @override
  ConsumerState<PermisosNivelPage> createState() => _PermisosNivelPageState();
}

class _PermisosNivelPageState extends ConsumerState<PermisosNivelPage> {
  List<NivelSeg> _niveles = [];
  List<PermisoCat> _catalogo = [];
  bool _catalogoCargado = false,
      _cargandoCatalogo = true,
      _cargandoAsig = false,
      _guardando = false;
  String _errorCatalogo = '', _errorAsig = '', _errorGuardado = '';
  int? _nivel;
  Set<String> _sel = {}, _orig = {};
  final _filtro = TextEditingController();

  SeguridadAdminRepository get _repo =>
      ref.read(seguridadAdminRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _cargarCatalogo();
  }

  @override
  void dispose() {
    _filtro.dispose();
    super.dispose();
  }

  Future<void> _cargarCatalogo() async {
    setState(() {
      _cargandoCatalogo = true;
      _errorCatalogo = '';
    });
    try {
      final r = await Future.wait([_repo.niveles(), _repo.catalogo()]);
      if (!mounted) return;
      setState(() {
        _niveles = r[0] as List<NivelSeg>;
        _catalogo = r[1] as List<PermisoCat>;
        _catalogoCargado = true;
        if (_catalogo.isEmpty) {
          _errorCatalogo =
              'El catálogo de permisos está vacío o no se pudo cargar.';
        }
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _catalogoCargado = false;
          _errorCatalogo = e.message;
        });
      }
    } finally {
      if (mounted) setState(() => _cargandoCatalogo = false);
    }
  }

  bool get _hayCambios =>
      _sel.length != _orig.length || _sel.any((c) => !_orig.contains(c));

  Future<void> _seleccionarNivel(int n) async {
    if (_nivel == n) return;
    if (_nivel != null && _hayCambios) {
      final ok = await confirmarDialogo(
        context,
        titulo: 'Cambios sin guardar',
        mensaje: 'Tienes cambios sin guardar en el nivel actual. Si cambias de nivel se perderán. ¿Deseas continuar?',
        confirmar: 'Continuar',
        advertencia: true,
      );
      if (!ok || !mounted) return;
    }
    setState(() => _nivel = n);
    await _cargarAsignaciones();
  }

  Future<void> _cargarAsignaciones() async {
    final n = _nivel;
    if (n == null) return;
    setState(() {
      _cargandoAsig = true;
      _errorAsig = '';
      _errorGuardado = '';
    });
    try {
      final permisos = await _repo.permisosDeNivel(n);
      if (!mounted || _nivel != n) return;
      final s = {...permisos};
      if (n == 0) s.addAll(_nivel0Obligatorios);
      setState(() {
        _sel = s;
        _orig = {...s};
      });
    } on ApiException catch (e) {
      if (!mounted || _nivel != n) return;
      setState(() {
        _errorAsig = e.message;
        _sel = {};
        _orig = {};
      });
    } finally {
      if (mounted && _nivel == n) setState(() => _cargandoAsig = false);
    }
  }

  bool _bloqueado(String codigo) =>
      _nivel == 0 && _nivel0Obligatorios.contains(codigo);

  /// No se conceden permisos nuevos inactivos; los ya asignados se pueden seguir retirando.
  bool _editable(PermisoCat p) {
    if (_bloqueado(p.codigo)) return false;
    if (!p.activo) return _orig.contains(p.codigo);
    return true;
  }

  Future<void> _guardar() async {
    final nivel = _nivel;
    if (_guardando || nivel == null || !_catalogoCargado || _cargandoAsig) {
      return;
    }
    final nombre =
        _niveles.where((x) => x.nivel == nivel).firstOrNull?.etiqueta ??
        'Nivel $nivel';
    final ok = await confirmarDialogo(
      context,
      titulo: 'Guardar permisos',
      mensaje:
          'Vas a reemplazar los permisos de "$nombre". Este cambio afecta de inmediato a todos los usuarios de ese nivel. ¿Deseas continuar?',
      confirmar: 'Guardar',
      advertencia: true,
    );
    if (!ok || !mounted) return;

    // Se envía TODO lo marcado, aunque el filtro lo esté ocultando.
    final seleccion = {..._sel};
    if (nivel == 0) seleccion.addAll(_nivel0Obligatorios);
    setState(() {
      _guardando = true;
      _errorGuardado = '';
    });
    try {
      await _repo.guardarPermisosDeNivel(nivel, seleccion.toList(), nombre);
      if (!mounted) return;
      ref
          .read(avisoProvider.notifier)
          .exito('Permisos de "$nombre" actualizados correctamente.');
      if (_nivel == nivel) await _cargarAsignaciones();
      // Si el nivel editado es el del usuario autenticado, sus permisos pueden haber cambiado.
      await ref.read(authControllerProvider.notifier).refrescarPermisos();
      if (!ref
          .read(authControllerProvider)
          .tiene(PermisosAdmin.seguridadAdministrar)) {
        ref
            .read(avisoProvider.notifier)
            .error(
              'Perdiste el permiso para administrar la seguridad del sistema.',
            );
        ref.read(rutaActualProvider.notifier).ir(RutaAdmin.dashboards);
      }
    } on ApiException catch (e) {
      // No se reintenta ni se pisa la selección local: el usuario decide si recarga.
      if (mounted) setState(() => _errorGuardado = e.message);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Widget _alerta(String texto, {VoidCallback? reintentar}) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: const Color(0xFFF8D7DA),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(texto, style: const TextStyle(color: Color(0xFF842029))),
        ),
        if (reintentar != null)
          OutlinedButton.icon(
            onPressed: _cargandoCatalogo || _cargandoAsig ? null : reintentar,
            icon: const FaIcon(FontAwesomeIcons.rotateRight, size: 12),
            label: const Text('Reintentar'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Tk.peligro,
              side: const BorderSide(color: Tk.peligro),
            ),
          ),
      ],
    ),
  );

  List<MapEntry<String, List<PermisoCat>>> _grupos() {
    final t = _filtro.text.trim().toLowerCase();
    final mapa = <String, List<PermisoCat>>{};
    for (final p in _catalogo) {
      final modulo = (p.modulo ?? '').trim().isEmpty
          ? 'General'
          : p.modulo!.trim();
      if (t.isNotEmpty &&
          !(p.codigo.toLowerCase().contains(t) ||
              (p.nombre ?? '').toLowerCase().contains(t) ||
              (p.descripcion ?? '').toLowerCase().contains(t) ||
              modulo.toLowerCase().contains(t))) {
        continue;
      }
      mapa.putIfAbsent(modulo, () => []).add(p);
    }
    return mapa.entries.toList();
  }

  Widget _badge(String t, Color fondo, Color texto) => Container(
    margin: const EdgeInsets.only(left: 6),
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      color: fondo,
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(t, style: TextStyle(fontSize: 11, color: texto)),
  );

  Widget _fila(PermisoCat p) {
    final editable = _editable(p);
    final marcado = _sel.contains(p.codigo);
    return InkWell(
      onTap: editable
          ? () => setState(() {
              if (!_sel.remove(p.codigo)) _sel.add(p.codigo);
            })
          : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              value: marcado,
              visualDensity: VisualDensity.compact,
              onChanged: editable
                  ? (_) => setState(() {
                      if (!_sel.remove(p.codigo)) _sel.add(p.codigo);
                    })
                  : null,
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          p.codigo,
                          style: TextStyle(
                            fontFamily: 'Consolas',
                            fontSize: 13,
                            color: editable ? Tk.texto : Tk.textoSuave,
                          ),
                        ),
                        if ((p.nombre ?? '').isNotEmpty)
                          Text(
                            ' — ${p.nombre}',
                            style: TextStyle(
                              color: editable ? Tk.texto : Tk.textoSuave,
                            ),
                          ),
                        if (!p.activo)
                          _badge(
                            'Inactivo',
                            const Color(0xFF6C757D),
                            Colors.white,
                          ),
                        if (_bloqueado(p.codigo))
                          _badge(
                            'Obligatorio en nivel 0',
                            const Color(0xFFFFC107),
                            Colors.black,
                          ),
                      ],
                    ),
                    if ((p.descripcion ?? '').isNotEmpty)
                      Text(
                        p.descripcion!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Tk.textoSuave,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final grupos = _nivel == null
        ? const <MapEntry<String, List<PermisoCat>>>[]
        : _grupos();
    return VeloCarga(
      cargando: _cargandoCatalogo || _cargandoAsig,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Tk.bordeSuave)),
              ),
              padding: const EdgeInsets.only(bottom: 6),
              child: const Text(
                'Seguridad > Permisos por nivel',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Estos permisos los comparten todos los usuarios del nivel seleccionado. Para configurar el nivel de un usuario puntual, usa la pantalla de Usuarios.',
              style: TextStyle(fontSize: 13, color: Tk.textoSuave),
            ),
            const SizedBox(height: 8),
            if (_errorCatalogo.isNotEmpty)
              _alerta(_errorCatalogo, reintentar: _cargarCatalogo),
            if (_catalogoCargado)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final n in _niveles)
                    _nivel == n.nivel
                        ? FilledButton(
                            onPressed: () => _seleccionarNivel(n.nivel),
                            child: Text(n.etiqueta),
                          )
                        : OutlinedButton(
                            onPressed: () => _seleccionarNivel(n.nivel),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF667286),
                              side: const BorderSide(color: Color(0xFF667286)),
                            ),
                            child: Text(n.etiqueta),
                          ),
                ],
              ),
            const SizedBox(height: 10),
            if (_catalogoCargado && _nivel != null) ...[
              if (_errorAsig.isNotEmpty)
                _alerta(_errorAsig, reintentar: _cargarAsignaciones),
              if (_errorAsig.isEmpty && !_cargandoAsig) ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    width: 520,
                    child: TextField(
                      controller: _filtro,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'Código, nombre, módulo...',
                        prefixIcon: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          child: Text(
                            'Filtrar',
                            style: TextStyle(color: Tk.textoMedio),
                          ),
                        ),
                        prefixIconConstraints: const BoxConstraints(
                          minWidth: 0,
                          minHeight: 0,
                        ),
                        suffixIcon: IconButton(
                          tooltip: 'Limpiar',
                          onPressed: _filtro.text.isEmpty
                              ? null
                              : () => setState(_filtro.clear),
                          icon: const FaIcon(FontAwesomeIcons.xmark, size: 13),
                        ),
                      ),
                    ),
                  ),
                ),
                if (_filtro.text.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Text(
                      'El filtro solo oculta filas de la vista; todo lo que está marcado se envía al guardar.',
                      style: TextStyle(fontSize: 12, color: Tk.textoSuave),
                    ),
                  ),
                const SizedBox(height: 8),
                if (_errorGuardado.isNotEmpty) _alerta(_errorGuardado),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: Tk.bordeSuave),
                      color: Colors.white,
                    ),
                    child: grupos.isEmpty
                        ? const Center(
                            child: Text(
                              'No hay permisos que coincidan con el filtro',
                              style: TextStyle(color: Tk.textoSuave),
                            ),
                          )
                        : ListView(
                            children: [
                              for (final g in grupos) ...[
                                Container(
                                  width: double.infinity,
                                  color: const Color(0xFFF1F3F6),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  child: Text(
                                    g.key,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                for (final p in g.value) _fila(p),
                              ],
                            ],
                          ),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: _guardando ? null : _guardar,
                    child: Text(
                      _guardando ? 'Guardando...' : 'Guardar cambios',
                    ),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
