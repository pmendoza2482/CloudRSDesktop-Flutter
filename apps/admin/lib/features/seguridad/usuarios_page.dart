import 'package:cloudrs_core/auth/auth_controller.dart';
import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../../data/seguridad_admin_repository.dart';
import '../../ui/catalogo/catalogo_page.dart';
import '../../ui/catalogo/catalogo_ui.dart';
import '../shell/rutas_admin.dart';
import '../shell/permisos_admin.dart';
import '../shell/shell_state.dart';

const _maxLogin = 15, _maxNombres = 45, _maxApellidos = 45, _maxTelefono = 20;

/// Niveles (0-5) con su nombre, cargados una vez para toda la sesión de la pantalla.
final nivelesSeguridadProvider = FutureProvider.autoDispose<List<NivelSeg>>(
  (ref) => ref.read(seguridadAdminRepositoryProvider).niveles(),
);

/// `SeguridadUsuariosComponent`: Seguridad > Usuarios (requiere `seguridad.administrar`).
/// La web no implementa "Eliminar" ni hace configurables los botones con el modo seguridad.
class UsuariosPage extends ConsumerWidget {
  const UsuariosPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(seguridadAdminRepositoryProvider);
    final niveles =
        ref.watch(nivelesSeguridadProvider).value ?? const <NivelSeg>[];
    String nombreNivel(int n) =>
        niveles.where((x) => x.nivel == n).firstOrNull?.etiqueta ?? 'Nivel $n';
    return CatalogoPage<UsuarioSeg>(
      titulo: 'Seguridad > Usuarios',
      placeholderBusqueda: 'Nombres, apellidos...',
      cargar: (p, f) => repo.usuarios(pagina: p, filtro: f),
      idDe: (u) => u.id,
      vacio: 'No hay usuarios para mostrar',
      columnas: [
        ColumnaCat.texto<UsuarioSeg>('Login', (u) => u.login),
        ColumnaCat.texto<UsuarioSeg>('Nombres', (u) => u.nombres),
        ColumnaCat.texto<UsuarioSeg>('Apellidos', (u) => u.apellidos),
        ColumnaCat.texto<UsuarioSeg>('Teléfono', (u) => u.telefono ?? ''),
        ColumnaCat<UsuarioSeg>(
          titulo: 'Nivel de seguridad',
          celda: (u) => Text(nombreNivel(u.nivel)),
          orden: (u) => u.nivel,
        ),
      ],
      textoNuevo: 'Nuevo usuario',
      textoPropiedades: 'Propiedades de usuario',
      textoEliminar: 'Eliminar usuario',
      nuevo: (c) => abrirModal(c, const _NuevoUsuarioDialog()),
      editar: (c, u) async {
        try {
          final completo = await repo.usuarioPorId(u.id);
          if (!c.mounted) return false;
          return await abrirModal(c, _EditarUsuarioDialog(usuario: completo));
        } on ApiException catch (e) {
          ref.read(avisoProvider.notifier).error(e.message);
          return false;
        }
      },
    );
  }
}

class _SelectorNivel extends StatelessWidget {
  const _SelectorNivel({
    required this.niveles,
    required this.valor,
    required this.onCambio,
    required this.ayuda,
  });
  final List<NivelSeg> niveles;
  final int? valor;
  final ValueChanged<int?> onCambio;
  final String ayuda;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const EtiquetaCampo('Nivel de seguridad', requerido: true),
      DropdownButtonFormField<int>(
        initialValue: valor,
        isExpanded: true,
        hint: const Text('Selecciona un nivel...'),
        decoration: const InputDecoration(isDense: true),
        items: [
          for (final n in niveles)
            DropdownMenuItem(value: n.nivel, child: Text(n.etiqueta)),
        ],
        onChanged: onCambio,
      ),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          ayuda,
          style: const TextStyle(fontSize: 12, color: Tk.textoSuave),
        ),
      ),
    ],
  );
}

class _NuevoUsuarioDialog extends ConsumerStatefulWidget {
  const _NuevoUsuarioDialog();

  @override
  ConsumerState<_NuevoUsuarioDialog> createState() =>
      _NuevoUsuarioDialogState();
}

class _NuevoUsuarioDialogState extends ConsumerState<_NuevoUsuarioDialog> {
  final _login = TextEditingController(),
      _tel = TextEditingController(),
      _nombres = TextEditingController();
  final _apellidos = TextEditingController(),
      _pass = TextEditingController(),
      _confirmar = TextEditingController();
  bool _verPass = false, _verConfirmar = false, _guardando = false;
  int?
  _nivel; // sin valor por defecto a propósito: no se preselecciona el nivel 0

  @override
  void initState() {
    super.initState();
    // Para mostrar al instante "Las contraseñas no coinciden".
    _pass.addListener(_refrescar);
    _confirmar.addListener(_refrescar);
  }

  void _refrescar() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final c in [_login, _tel, _nombres, _apellidos, _pass, _confirmar]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _validar() {
    final l = _login.text.trim(),
        n = _nombres.text.trim(),
        a = _apellidos.text.trim();
    if (l.isEmpty) return 'El login es obligatorio.';
    if (l.length > _maxLogin) {
      return 'El login admite máximo $_maxLogin caracteres.';
    }
    if (n.isEmpty) return 'Los nombres son obligatorios.';
    if (n.length > _maxNombres) {
      return 'Los nombres admiten máximo $_maxNombres caracteres.';
    }
    if (a.isEmpty) return 'Los apellidos son obligatorios.';
    if (a.length > _maxApellidos) {
      return 'Los apellidos admiten máximo $_maxApellidos caracteres.';
    }
    if (_pass.text.isEmpty) return 'La contraseña es obligatoria.';
    if (_pass.text != _confirmar.text) return 'Las contraseñas no coinciden.';
    if (_tel.text.trim().length > _maxTelefono) {
      return 'El teléfono admite máximo $_maxTelefono caracteres.';
    }
    if (_nivel == null) return 'Selecciona el nivel de seguridad.';
    return null;
  }

  Future<void> _guardar() async {
    final aviso = ref.read(avisoProvider.notifier);
    if (_guardando) return;
    if (!ref
        .read(authControllerProvider)
        .tiene(PermisosAdmin.seguridadAdministrar)) {
      return aviso.error('No tienes permiso para crear usuarios.');
    }
    final error = _validar();
    if (error != null) return aviso.error(error);
    setState(() => _guardando = true);
    try {
      await ref
          .read(seguridadAdminRepositoryProvider)
          .crearUsuario(
            login: _login.text.trim(),
            nombres: _nombres.text.trim(),
            apellidos: _apellidos.text.trim(),
            contrasena: _pass.text,
            telefono: _tel.text.trim().isEmpty ? null : _tel.text.trim(),
            nivel: _nivel!,
          );
      aviso.exito('Usuario creado exitosamente.');
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      aviso.error(
        e.message,
      ); // el diálogo sigue abierto para corregir y reintentar
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Widget _ojo(bool visible, VoidCallback alt) => IconButton(
    tooltip: 'Mostrar/Ocultar contraseña',
    onPressed: _guardando ? null : alt,
    icon: FaIcon(
      visible ? FontAwesomeIcons.eyeSlash : FontAwesomeIcons.eye,
      size: 14,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final niveles =
        ref.watch(nivelesSeguridadProvider).value ??
        [for (var i = 0; i <= 5; i++) NivelSeg(i)];
    final noCoinciden =
        _confirmar.text.isNotEmpty && _pass.text != _confirmar.text;
    Widget fila(Widget a, Widget b) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: a),
          const SizedBox(width: 12),
          Expanded(child: b),
        ],
      ),
    );
    return ModalCatalogo(
      titulo: 'Nuevo usuario',
      guardarTexto: 'Guardar',
      guardando: _guardando,
      onGuardar: _guardar,
      child: Column(
        children: [
          fila(
            CampoTexto(
              etiqueta: 'Login',
              controller: _login,
              requerido: true,
              maxLength: _maxLogin,
            ),
            CampoTexto(
              etiqueta: 'Teléfono',
              controller: _tel,
              maxLength: _maxTelefono,
            ),
          ),
          fila(
            CampoTexto(
              etiqueta: 'Nombres',
              controller: _nombres,
              requerido: true,
              maxLength: _maxNombres,
            ),
            CampoTexto(
              etiqueta: 'Apellidos',
              controller: _apellidos,
              requerido: true,
              maxLength: _maxApellidos,
            ),
          ),
          fila(
            CampoTexto(
              etiqueta: 'Contraseña',
              controller: _pass,
              requerido: true,
              oculto: !_verPass,
              sufijo: _ojo(
                _verPass,
                () => setState(() => _verPass = !_verPass),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CampoTexto(
                  etiqueta: 'Confirmar contraseña',
                  controller: _confirmar,
                  requerido: true,
                  oculto: !_verConfirmar,
                  sufijo: _ojo(
                    _verConfirmar,
                    () => setState(() => _verConfirmar = !_verConfirmar),
                  ),
                ),
                if (noCoinciden)
                  const Text(
                    'Las contraseñas no coinciden',
                    style: TextStyle(fontSize: 12, color: Tk.peligro),
                  ),
              ],
            ),
          ),
          _SelectorNivel(
            niveles: niveles,
            valor: _nivel,
            onCambio: (v) => setState(() => _nivel = v),
            ayuda: 'El nivel determina los permisos que tendrá el usuario en el sistema.',
          ),
        ],
      ),
    );
  }
}

class _EditarUsuarioDialog extends ConsumerStatefulWidget {
  const _EditarUsuarioDialog({required this.usuario});
  final UsuarioSeg usuario;

  @override
  ConsumerState<_EditarUsuarioDialog> createState() =>
      _EditarUsuarioDialogState();
}

class _EditarUsuarioDialogState extends ConsumerState<_EditarUsuarioDialog> {
  late final _login = TextEditingController(text: widget.usuario.login);
  late final _tel = TextEditingController(text: widget.usuario.telefono ?? '');
  late final _nombres = TextEditingController(text: widget.usuario.nombres);
  late final _apellidos = TextEditingController(text: widget.usuario.apellidos);
  late int? _nivel = widget.usuario.nivel;
  bool _guardandoDatos = false, _guardandoNivel = false, _huboCambios = false;
  String _errorDatos = '', _errorNivel = '';

  @override
  void dispose() {
    for (final c in [_login, _tel, _nombres, _apellidos]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _puede => ref
      .read(authControllerProvider)
      .tiene(PermisosAdmin.seguridadAdministrar);

  String? _validar() {
    final l = _login.text.trim(),
        n = _nombres.text.trim(),
        a = _apellidos.text.trim();
    if (l.isEmpty) return 'El login es obligatorio.';
    if (l.length > _maxLogin) {
      return 'El login admite máximo $_maxLogin caracteres.';
    }
    if (n.isEmpty) return 'Los nombres son obligatorios.';
    if (n.length > _maxNombres) {
      return 'Los nombres admiten máximo $_maxNombres caracteres.';
    }
    if (a.isEmpty) return 'Los apellidos son obligatorios.';
    if (a.length > _maxApellidos) {
      return 'Los apellidos admiten máximo $_maxApellidos caracteres.';
    }
    if (_tel.text.trim().length > _maxTelefono) {
      return 'El teléfono admite máximo $_maxTelefono caracteres.';
    }
    return null;
  }

  /// Sección A: datos del usuario (independiente del nivel).
  Future<void> _guardarDatos() async {
    if (_guardandoDatos) return;
    if (!_puede) {
      return setState(
        () => _errorDatos = 'No tienes permiso para editar usuarios.',
      );
    }
    final v = _validar();
    if (v != null) return setState(() => _errorDatos = v);
    setState(() {
      _guardandoDatos = true;
      _errorDatos = '';
    });
    try {
      await ref
          .read(seguridadAdminRepositoryProvider)
          .actualizarDatos(
            widget.usuario.id,
            login: _login.text.trim(),
            nombres: _nombres.text.trim(),
            apellidos: _apellidos.text.trim(),
            telefono: _tel.text.trim().isEmpty ? null : _tel.text.trim(),
          );
      _huboCambios = true;
      ref.read(avisoProvider.notifier).exito('Datos del usuario actualizados.');
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorDatos = e.message);
    } finally {
      if (mounted) setState(() => _guardandoDatos = false);
    }
  }

  /// Sección B: nivel de seguridad. Si es el propio usuario, refresca permisos y sale si pierde acceso.
  Future<void> _guardarNivel() async {
    if (_guardandoNivel) return;
    if (!_puede) {
      return setState(
        () => _errorNivel =
            'No tienes permiso para cambiar el nivel de seguridad.',
      );
    }
    if (_nivel == null) {
      return setState(() => _errorNivel = 'Selecciona el nivel de seguridad.');
    }
    final esActual =
        ref.read(authControllerProvider).usuario?.id == widget.usuario.id;
    setState(() {
      _guardandoNivel = true;
      _errorNivel = '';
    });
    try {
      await ref
          .read(seguridadAdminRepositoryProvider)
          .actualizarNivel(widget.usuario.id, _nivel!);
      _huboCambios = true;
      ref.read(avisoProvider.notifier).exito('Nivel de seguridad actualizado.');
      if (esActual) {
        await ref.read(authControllerProvider.notifier).refrescarPermisos();
        if (!ref
            .read(authControllerProvider)
            .tiene(PermisosAdmin.seguridadAdministrar)) {
          ref
              .read(avisoProvider.notifier)
              .error(
                'Tu nivel cambió y ya no tienes permiso para administrar usuarios.',
              );
          ref.read(rutaActualProvider.notifier).ir(RutaAdmin.dashboards);
          if (mounted) Navigator.of(context).pop(true);
        }
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorNivel = e.message);
    } finally {
      if (mounted) setState(() => _guardandoNivel = false);
    }
  }

  Widget _error(String t) => t.isEmpty
      ? const SizedBox.shrink()
      : Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFFF8D7DA),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(t, style: const TextStyle(color: Color(0xFF842029))),
        );

  @override
  Widget build(BuildContext context) {
    final niveles =
        ref.watch(nivelesSeguridadProvider).value ??
        [for (var i = 0; i <= 5; i++) NivelSeg(i)];
    Widget fila(Widget a, Widget b) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: a),
          const SizedBox(width: 12),
          Expanded(child: b),
        ],
      ),
    );
    return ModalCatalogo(
      resultadoAlCerrar: () => _huboCambios,
      titulo: 'Propiedades del usuario',
      guardarTexto: '',
      soloCerrar: true,
      onGuardar: () {},
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SeccionForm(
            'Datos del usuario',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                fila(
                  CampoTexto(
                    etiqueta: 'Login',
                    controller: _login,
                    requerido: true,
                    maxLength: _maxLogin,
                  ),
                  CampoTexto(
                    etiqueta: 'Teléfono',
                    controller: _tel,
                    maxLength: _maxTelefono,
                  ),
                ),
                fila(
                  CampoTexto(
                    etiqueta: 'Nombres',
                    controller: _nombres,
                    requerido: true,
                    maxLength: _maxNombres,
                  ),
                  CampoTexto(
                    etiqueta: 'Apellidos',
                    controller: _apellidos,
                    requerido: true,
                    maxLength: _maxApellidos,
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: _guardandoDatos ? null : _guardarDatos,
                    child: Text(
                      _guardandoDatos ? 'Guardando...' : 'Guardar datos',
                    ),
                  ),
                ),
                _error(_errorDatos),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SeccionForm(
            'Nivel de seguridad',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SelectorNivel(
                  niveles: niveles,
                  valor: _nivel,
                  onCambio: (v) => setState(() => _nivel = v),
                  ayuda: 'Cambiar el nivel cambia de inmediato los permisos que tiene este usuario en el sistema.',
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: _guardandoNivel ? null : _guardarNivel,
                    child: Text(
                      _guardandoNivel ? 'Guardando...' : 'Guardar nivel',
                    ),
                  ),
                ),
                _error(_errorNivel),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
