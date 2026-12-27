import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cloudrs_core/config/app_config.dart';
import 'package:cloudrs_core/network/api_client.dart';
import 'package:cloudrs_core/providers.dart';
import 'package:cloudrs_core/theme/app_theme.dart';

/// Configuración de la instalación: URL del backend y número de caja de ESTA PC.
/// Se muestra al primer arranque y desde el engranaje de la pantalla de login.
class SetupPage extends ConsumerStatefulWidget {
  const SetupPage({
    super.key,
    this.puedeCancelar = false,
    this.pedirTerminal = true,
  });
  final bool puedeCancelar;

  /// El POS pide el número de caja; Administración solo la URL (conserva el valor guardado).
  final bool pedirTerminal;

  @override
  ConsumerState<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends ConsumerState<SetupPage> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _url;
  late final TextEditingController _terminal;
  bool _insecure = false;
  bool _probando = false;
  bool _guardando = false;
  String? _resultado;
  bool _resultadoOk = false;

  @override
  void initState() {
    super.initState();
    final c = ref.read(appConfigProvider).requireValue;
    _url = TextEditingController(text: c.baseUrl);
    _terminal = TextEditingController(text: c.terminalNumero?.toString() ?? '');
    _insecure = c.permitirCertificadoNoConfiable;
  }

  @override
  void dispose() {
    _url.dispose();
    _terminal.dispose();
    super.dispose();
  }

  String? _validarUrl(String? v) {
    if (AppConfig.normalizarBaseUrl(v ?? '').isEmpty) {
      return 'Ingrese una URL válida, p. ej. https://servidor:7073/api';
    }
    return null;
  }

  String? _validarTerminal(String? v) {
    final n = int.tryParse((v ?? '').trim());
    return (n == null || n <= 0)
        ? 'Ingrese un número de caja mayor que 0'
        : null;
  }

  /// Considera "alcanzable" cualquier respuesta HTTP (aunque sea 401/404/405):
  /// solo un fallo de conexión/DNS/TLS indica URL incorrecta.
  Future<void> _probar() async {
    if (_validarUrl(_url.text) != null) {
      _form.currentState!.validate();
      return;
    }
    setState(() {
      _probando = true;
      _resultado = null;
    });
    final cfg = AppConfig(
      baseUrl: AppConfig.normalizarBaseUrl(_url.text),
      permitirCertificadoNoConfiable: _insecure,
    );
    try {
      final dio = ApiClient.crearBasico(cfg);
      dio.options.validateStatus = (_) => true;
      dio.options.connectTimeout = const Duration(seconds: 8);
      final r = await dio.get<dynamic>('/Auth/login');
      setState(() {
        _resultadoOk = true;
        _resultado = 'Servidor alcanzado (HTTP ${r.statusCode}).';
      });
    } on DioException catch (e) {
      setState(() {
        _resultadoOk = false;
        _resultado = switch (e.type) {
          DioExceptionType.badCertificate => 'Certificado no confiable. Active la opción de certificado autofirmado solo en desarrollo.',
          DioExceptionType.connectionTimeout =>
            'Tiempo de espera agotado. Verifique la URL y la red.',
          _ => 'No se pudo conectar con el servidor. Verifique la URL.',
        };
      });
    } finally {
      if (mounted) setState(() => _probando = false);
    }
  }

  Future<void> _guardar() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _guardando = true);
    try {
      await ref
          .read(appConfigProvider.notifier)
          .guardar(
            AppConfig(
              baseUrl: AppConfig.normalizarBaseUrl(_url.text),
              terminalNumero: widget.pedirTerminal
                  ? int.parse(_terminal.text.trim())
                  : ref.read(appConfigProvider).requireValue.terminalNumero,
              permitirCertificadoNoConfiable: _insecure,
            ),
          );
      if (mounted && widget.puedeCancelar) Navigator.of(context).maybePop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _resultadoOk = false;
          _resultado = 'No se pudo guardar la configuración: $e';
        });
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ruta = ref.read(configStoreProvider).ultimaRuta;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Card(
            elevation: 2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: Tk.bordeSuave),
            ),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Form(
                key: _form,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Configuración de la instalación',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Estos datos se guardan en esta PC y los comparten todos sus usuarios.',
                      style: TextStyle(color: Tk.textoSuave),
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      controller: _url,
                      validator: _validarUrl,
                      autofocus: true,
                      decoration: const InputDecoration(
                        labelText: 'URL base del backend',
                        hintText: 'https://servidor:7073/api',
                      ),
                    ),
                    if (widget.pedirTerminal) ...[
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _terminal,
                        validator: _validarTerminal,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Número de caja / terminal',
                          helperText: 'Debe existir en el sistema. Cada PC de la tienda usa un número distinto.',
                        ),
                      ),
                    ],
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _insecure,
                      onChanged: (v) => setState(() => _insecure = v ?? false),
                      title: const Text(
                        'Permitir certificado autofirmado (solo desarrollo)',
                      ),
                    ),
                    if (_resultado != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          _resultado!,
                          style: TextStyle(
                            color: _resultadoOk
                                ? Tk.verdeOscuro
                                : Tk.bootstrapDanger,
                          ),
                        ),
                      ),
                    Row(
                      children: [
                        OutlinedButton.icon(
                          onPressed: _probando ? null : _probar,
                          icon: _probando
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.network_check, size: 18),
                          label: const Text('Probar conexión'),
                        ),
                        const Spacer(),
                        if (widget.puedeCancelar)
                          TextButton(
                            onPressed: () => Navigator.of(context).maybePop(),
                            child: const Text('Cancelar'),
                          ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: _guardando ? null : _guardar,
                          child: const Text('Guardar'),
                        ),
                      ],
                    ),
                    if (ruta != null) ...[
                      const SizedBox(height: 14),
                      Text(
                        'Archivo: $ruta',
                        style: const TextStyle(fontSize: 11, color: Tk.hint),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
