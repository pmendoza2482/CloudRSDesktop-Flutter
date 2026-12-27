import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/setup/setup_page.dart';
import 'package:cloudrs_core/auth/auth_controller.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({
    super.key,
    required this.subtitulo,
    this.setupPedirTerminal = false,
  });

  /// Texto bajo el logo, p. ej. "Punto de venta · Caja 1" o "Administración".
  final String subtitulo;

  /// El engranaje abre la configuración pidiendo (o no) el número de caja.
  final bool setupPedirTerminal;

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _login = TextEditingController();
  final _clave = TextEditingController();
  final _claveFoco = FocusNode();
  bool _cargando = false;
  bool _ver = false;
  String? _error;

  @override
  void dispose() {
    _login.dispose();
    _clave.dispose();
    _claveFoco.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    if (_cargando) return;
    if (_login.text.trim().isEmpty || _clave.text.isEmpty) {
      setState(() => _error = 'Ingrese usuario y contraseña.');
      return;
    }
    setState(() {
      _cargando = true;
      _error = null;
    });
    final error = await ref
        .read(authControllerProvider.notifier)
        .iniciarSesion(_login.text, _clave.text);
    if (!mounted) return;
    setState(() {
      _cargando = false;
      _error = error;
      if (error != null) _clave.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Card(
                elevation: 2,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: Tk.bordeSuave),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'CLOUDRS',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          color: Tk.primario,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.subtitulo,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Tk.textoSuave),
                      ),
                      const SizedBox(height: 22),
                      TextField(
                        controller: _login,
                        autofocus: true,
                        textInputAction: TextInputAction.next,
                        onSubmitted: (_) => _claveFoco.requestFocus(),
                        decoration: const InputDecoration(labelText: 'Usuario'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _clave,
                        focusNode: _claveFoco,
                        obscureText: !_ver,
                        onSubmitted: (_) => _entrar(),
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(128),
                        ],
                        decoration: InputDecoration(
                          labelText: 'Contraseña',
                          suffixIcon: IconButton(
                            tooltip: _ver ? 'Ocultar' : 'Mostrar',
                            icon: Icon(
                              _ver ? Icons.visibility_off : Icons.visibility,
                              size: 18,
                            ),
                            onPressed: () => setState(() => _ver = !_ver),
                          ),
                        ),
                      ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(
                            _error!,
                            style: const TextStyle(color: Tk.bootstrapDanger),
                          ),
                        ),
                      const SizedBox(height: 18),
                      FilledButton(
                        onPressed: _cargando ? null : _entrar,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: _cargando
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text('Iniciar sesión'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            right: 12,
            bottom: 12,
            child: IconButton(
              tooltip: 'Configuración de la instalación',
              icon: const FaIcon(
                FontAwesomeIcons.gear,
                size: 18,
                color: Tk.hint,
              ),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SetupPage(
                    puedeCancelar: true,
                    pedirTerminal: widget.setupPedirTerminal,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
