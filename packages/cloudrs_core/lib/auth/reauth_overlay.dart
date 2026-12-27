import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/auth/auth_controller.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';

/// Cubre la app por completo para pedir credenciales sin perder el estado de la pantalla
/// (carrito, cliente, etc.). Se usa en dos casos:
///  - Bloqueo manual (F9): cualquier usuario con permiso de acceso puede continuar.
///  - Sesión vencida: solo el mismo usuario (el campo de usuario queda fijo).
class ReautenticacionOverlay extends ConsumerStatefulWidget {
  const ReautenticacionOverlay({
    super.key,
    required this.sesionVencida,
    required this.loginActual,
    this.onDesbloqueado,
  });

  /// Se invoca tras reautenticar con éxito (p. ej. el POS quita su bloqueo de pantalla).
  final VoidCallback? onDesbloqueado;

  final bool sesionVencida;
  final String loginActual;

  @override
  ConsumerState<ReautenticacionOverlay> createState() =>
      _ReautenticacionOverlayState();
}

class _ReautenticacionOverlayState
    extends ConsumerState<ReautenticacionOverlay> {
  late final TextEditingController _login = TextEditingController(
    text: widget.sesionVencida ? widget.loginActual : '',
  );
  final _clave = TextEditingController();
  final _focoClave = FocusNode();
  bool _ocupado = false, _ver = false;
  String? _error;

  @override
  void dispose() {
    _login.dispose();
    _clave.dispose();
    _focoClave.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    if (_ocupado) return;
    if (_login.text.trim().isEmpty || _clave.text.isEmpty) {
      setState(() => _error = 'Ingrese usuario y contraseña.');
      return;
    }
    setState(() {
      _ocupado = true;
      _error = null;
    });
    final auth = ref.read(authControllerProvider.notifier);
    final error = await auth.reautenticar(_login.text, _clave.text);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _ocupado = false;
        _error = error;
        _clave.clear();
      });
      _focoClave.requestFocus();
      return;
    }
    widget.onDesbloqueado?.call();
    final u = ref.read(authControllerProvider).usuario;
    ref
        .read(avisoProvider.notifier)
        .exito('Sesión iniciada como ${u?.nombreCompleto ?? _login.text}');
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Material(
        color: Tk.fondo,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Tk.bordeSuave),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: FaIcon(
                      widget.sesionVencida
                          ? FontAwesomeIcons.clockRotateLeft
                          : FontAwesomeIcons.lock,
                      size: 32,
                      color: Tk.primario,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    widget.sesionVencida ? 'Sesión expirada' : 'POS bloqueado',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.sesionVencida
                        ? 'Vuelva a iniciar sesión para continuar. La venta en curso se conserva.'
                        : 'Inicie sesión para continuar. La venta en curso se conserva.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Tk.textoSuave, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _login,
                    readOnly: widget.sesionVencida,
                    autofocus: !widget.sesionVencida,
                    enabled: !_ocupado,
                    textInputAction: TextInputAction.next,
                    onSubmitted: (_) => _focoClave.requestFocus(),
                    decoration: const InputDecoration(labelText: 'Usuario'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _clave,
                    focusNode: _focoClave,
                    autofocus: widget.sesionVencida,
                    enabled: !_ocupado,
                    obscureText: !_ver,
                    onSubmitted: (_) => _entrar(),
                    decoration: InputDecoration(
                      labelText: 'Contraseña',
                      suffixIcon: IconButton(
                        tooltip: _ver ? 'Ocultar' : 'Mostrar',
                        icon: FaIcon(
                          _ver
                              ? FontAwesomeIcons.eyeSlash
                              : FontAwesomeIcons.eye,
                          size: 14,
                        ),
                        onPressed: () => setState(() => _ver = !_ver),
                      ),
                    ),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        _error!,
                        style: const TextStyle(
                          color: Tk.bootstrapDanger,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _ocupado ? null : _entrar,
                    child: _ocupado
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Iniciar sesión'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
