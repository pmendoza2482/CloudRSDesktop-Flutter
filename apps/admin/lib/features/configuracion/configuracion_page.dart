import 'package:cloudrs_core/auth/auth_controller.dart';
import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/avisos_host.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/configuracion_repository.dart';
import '../../ui/admin_ui.dart';
import '../shell/shell_state.dart';

/// Etiqueta personalizada editable: clave del backend + etiqueta visible.
typedef _Etiq = ({String clave, String label});

List<_Etiq> _gen(String prefijo, String label, int n) => [
  for (var i = 1; i <= n; i++)
    (clave: '$prefijo${i}_LABEL', label: '$label $i'),
];

/// Grupos de etiquetas por tipo de entidad (`etiquetasArticuloGrupos` / `etiquetasProveedorGrupos`).
List<List<_Etiq>> _gruposPorTipo(String tipo) {
  final numero = _gen('NUMEROPERSONALIZADO', 'Número personalizado', 5);
  final fecha = _gen('FECHAPERSONALIZADA', 'Fecha personalizada', 5);
  return switch (tipo) {
    'A' => [numero, fecha],
    'P' || 'C' => [
      _gen('TEXTOPERSONALIZADO', 'Texto personalizado', 4),
      numero,
      fecha,
    ],
    _ => const [],
  };
}

const _tipos = [('A', 'Artículos'), ('P', 'Proveedor'), ('C', 'Cliente')];

/// `ConfiguracionComponent`: datos de la tienda y parámetros de la aplicación.
///
/// No incluye la sección "Terminal" ni la "Señal de conexión del POS" de la web: en escritorio
/// el número de caja se configura en la instalación del POS, no desde el Administrador.
class ConfiguracionPage extends ConsumerStatefulWidget {
  const ConfiguracionPage({super.key});

  @override
  ConsumerState<ConfiguracionPage> createState() => _ConfiguracionPageState();
}

class _ConfiguracionPageState extends ConsumerState<ConfiguracionPage> {
  final _form = GlobalKey<FormState>();
  final _t = <String, TextEditingController>{};
  Map<String, dynamic> _datos = {};
  bool _listo =
      false; // GET /Configuracion respondió: si falló se bloquea Guardar
  bool _cargando = false;

  bool _venderSinInventario = false,
      _mostrarSalidasZ = false,
      _modulosWeb = false,
      _impuestoIncluido = false,
      _actualizarCostoOC = false;
  int _metodoCosto = 0;

  String _tipoEtiqueta = 'A';
  final _etiquetaCtl = <String, TextEditingController>{};
  final _etiquetaId = <String, int>{};
  final _etiquetaOriginal = <String, String>{};

  ConfiguracionRepository get _repo =>
      ref.read(configuracionRepositoryProvider);

  static const _campos = [
    'tienda',
    'direccion1',
    'direccion2',
    'pais',
    'departamento',
    'municipio',
    'zip',
    'telefono1',
    'telefono2',
    'correoElectronico',
    'formaPagoIdporDefecto',
    'diasExpiracionPedidos',
  ];

  @override
  void initState() {
    super.initState();
    for (final c in _campos) {
      _t[c] = TextEditingController();
    }
    for (final g in _gruposPorTipo('P').expand((x) => x).followedBy(_sub)) {
      _etiquetaCtl[g.clave] = TextEditingController();
    }
    _cargar();
    _cargarEtiquetas(_tipoEtiqueta);
  }

  static final List<_Etiq> _sub = _gen('SUBDESCRIPCION', 'Sub-descripción', 4);

  @override
  void dispose() {
    for (final c in [..._t.values, ..._etiquetaCtl.values]) {
      c.dispose();
    }
    super.dispose();
  }

  String _s(dynamic v) => v == null ? '' : '$v';

  void _aplicar(Map<String, dynamic> d) {
    _datos = d;
    for (final c in _campos) {
      _t[c]!.text = _s(d[c]);
    }
    _venderSinInventario = d['venderSinInventario'] == true;
    _mostrarSalidasZ = d['mostrarSalidasDetalladasEnZ'] == true;
    _modulosWeb = d['modulosWebActivos'] == true;
    _impuestoIncluido = d['impuestoIncluidoEnPrecio'] == true;
    _actualizarCostoOC = d['actualizarCostoImpuestoProvDesdeOC'] == true;
    _metodoCosto = (d['metodoActualizacionDeCosto'] as num?)?.toInt() == 1
        ? 1
        : 0;
  }

  Future<void> _cargar() async {
    setState(() => _cargando = true);
    try {
      final d = await _repo.obtener();
      if (!mounted) return;
      setState(() {
        _aplicar(d);
        _listo = true;
      });
    } on ApiException catch (e) {
      _listo = false;
      ref.read(avisoProvider.notifier).error(e.message);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _cargarEtiquetas(String tipo) async {
    for (final c in _etiquetaCtl.values) {
      c.clear();
    }
    _etiquetaId.clear();
    _etiquetaOriginal.clear();
    try {
      final lista = await _repo.etiquetas(tipo);
      if (!mounted || tipo != _tipoEtiqueta) return;
      final mapa = {for (final e in lista) e.clave: e};
      final claves = [
        ..._sub,
        ..._gruposPorTipo(tipo).expand((x) => x),
      ].map((e) => e.clave);
      setState(() {
        for (final e in lista) {
          if (e.id != 0) _etiquetaId[e.clave] = e.id;
        }
        for (final k in claves) {
          final v = mapa[k]?.valor ?? '';
          _etiquetaCtl[k]!.text = v;
          _etiquetaOriginal[k] = v;
        }
      });
    } on ApiException {
      // se conservan los campos vacíos, como en la web
    }
  }

  void _cambiarTipo(String tipo) {
    if (tipo == _tipoEtiqueta) return;
    setState(() => _tipoEtiqueta = tipo);
    _cargarEtiquetas(tipo);
  }

  // ---------------------------------------------------------------- guardar

  Future<void> _guardar() async {
    final aviso = ref.read(avisoProvider.notifier);
    if (_cargando) return;
    if (!_listo) {
      aviso.error(
        'No fue posible cargar la configuración; recarga la pantalla antes de guardar.',
      );
      return;
    }
    if (!_form.currentState!.validate()) {
      aviso.error('Por favor corrige los errores del formulario.');
      return;
    }
    final ok = await confirmarDialogo(
      context,
      titulo: 'Guardar configuración',
      mensaje: 'Vas a guardar la configuración, ¿Deseas continuar?',
      confirmar: 'Guardar',
    );
    if (!ok || !mounted) return;

    final dto = Map<String, dynamic>.from(_datos);
    for (final c in _campos) {
      final txt = _t[c]!.text.trim();
      dto[c] = switch (c) {
        'formaPagoIdporDefecto' => txt.isEmpty ? null : int.tryParse(txt),
        'diasExpiracionPedidos' => int.tryParse(txt),
        _ => _t[c]!.text,
      };
    }
    dto
      ..['venderSinInventario'] = _venderSinInventario
      ..['mostrarSalidasDetalladasEnZ'] = _mostrarSalidasZ
      ..['modulosWebActivos'] = _modulosWeb
      ..['impuestoIncluidoEnPrecio'] = _impuestoIncluido
      ..['actualizarCostoImpuestoProvDesdeOC'] = _actualizarCostoOC
      ..['metodoActualizacionDeCosto'] = _metodoCosto;

    setState(() => _cargando = true);
    try {
      final (mensaje, guardado) = await _repo.guardar(dto);
      if (!mounted) return;
      aviso.exito(mensaje);
      if (guardado != null) setState(() => _aplicar(guardado));
      // Refleja tienda y "módulos web" al instante en el header, avisos y demás pantallas.
      ref.invalidate(configuracionGeneralProvider);
      await _guardarEtiquetas();
    } on ApiException catch (e) {
      aviso.error(e.message);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _guardarEtiquetas() async {
    final u = ref.read(authControllerProvider).usuario;
    final modificadoPor = (u?.nombreCompleto.trim().isNotEmpty ?? false)
        ? u!.nombreCompleto.trim()
        : (u?.login ?? 'Desconocido');
    final claves = [
      ..._sub,
      ..._gruposPorTipo(_tipoEtiqueta).expand((x) => x),
    ].map((e) => e.clave);
    final cambios = <(String, int, String)>[];
    for (final k in claves) {
      final id = _etiquetaId[k];
      if (id == null) continue;
      final valor = _etiquetaCtl[k]!.text.trim();
      if (valor != (_etiquetaOriginal[k] ?? '')) cambios.add((k, id, valor));
    }
    if (cambios.isEmpty) return;
    final aviso = ref.read(avisoProvider.notifier);
    try {
      for (final c in cambios) {
        await _repo.actualizarEtiqueta(c.$2, c.$3, modificadoPor);
        _etiquetaOriginal[c.$1] = c.$3;
      }
      aviso.exito('Etiquetas personalizadas guardadas correctamente.');
    } on ApiException {
      aviso.error('Ocurrió un error al guardar las etiquetas personalizadas.');
    }
  }

  // --------------------------------------------------------------------- UI

  String? _max(String? v, int n) =>
      (v ?? '').length > n ? 'Se excedió el máximo de $n caracteres.' : null;

  Widget _campo(
    String clave,
    String label, {
    int max = 35,
    bool requerido = false,
    bool numerico = false,
    String? Function(String?)? validar,
    String? ayuda,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 13.5)),
        const SizedBox(height: 4),
        TextFormField(
          controller: _t[clave],
          keyboardType: numerico ? TextInputType.number : null,
          inputFormatters: numerico
              ? [FilteringTextInputFormatter.digitsOnly]
              : null,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          decoration: const InputDecoration(),
          validator: (v) {
            if (requerido && (v ?? '').trim().isEmpty) {
              return 'Este campo es obligatorio.';
            }
            if (validar != null) {
              final e = validar(v);
              if (e != null) return e;
            }
            return numerico ? null : _max(v, max);
          },
        ),
        if (ayuda != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              ayuda,
              style: const TextStyle(fontSize: 12.5, color: Tk.textoSuave),
            ),
          ),
      ],
    );
  }

  Widget _fila(List<Widget> hijos) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < hijos.length; i++) ...[
          if (i > 0) const SizedBox(width: 16),
          Expanded(child: hijos[i]),
        ],
      ],
    ),
  );

  Widget _seccion(String titulo, Widget child) => Container(
    margin: const EdgeInsets.only(top: 6, bottom: 8),
    padding: const EdgeInsets.all(16),
    width: double.infinity,
    decoration: BoxDecoration(
      color: Tk.superficie2,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (titulo.isNotEmpty) ...[
          Text(
            titulo,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
        ],
        child,
      ],
    ),
  );

  Widget _check(String texto, bool valor, ValueChanged<bool> alCambiar) =>
      InkWell(
        onTap: () => setState(() => alCambiar(!valor)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Checkbox(
              value: valor,
              onChanged: (v) => setState(() => alCambiar(v ?? false)),
            ),
            Flexible(child: Text(texto)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return VeloCarga(
      cargando: _cargando,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const EncabezadoPagina(
                titulo: 'Configuración',
                descripcion: 'Datos generales de la tienda y parámetros de la aplicación',
              ),
              TarjetaErp(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fila([
                      _campo('tienda', 'Nombre de la tienda', requerido: true),
                      _campo('direccion1', 'Dirección 1'),
                    ]),
                    _fila([
                      _campo('direccion2', 'Dirección 2'),
                      _campo('pais', 'País', max: 30),
                    ]),
                    _fila([
                      _campo('departamento', 'Departamento', max: 30),
                      _campo('municipio', 'Municipio', max: 30),
                      _campo('zip', 'ZIP', max: 15),
                    ]),
                    _fila([
                      _campo('telefono1', 'Teléfono 1', max: 15),
                      _campo('telefono2', 'Teléfono 2', max: 15),
                      _campo(
                        'correoElectronico',
                        'Correo electrónico',
                        max: 120,
                        validar: (v) {
                          final t = (v ?? '').trim();
                          if (t.isEmpty) return null;
                          return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                  .hasMatch(t)
                              ? null
                              : 'Formato de correo no válido.';
                        },
                      ),
                    ]),
                    _seccion(
                      'Opciones de Pago',
                      Row(
                        children: [
                          Expanded(
                            child: _campo(
                              'formaPagoIdporDefecto',
                              'Forma de pago por defecto (Id)',
                              numerico: true,
                            ),
                          ),
                          const Spacer(flex: 2),
                        ],
                      ),
                    ),
                    _seccion(
                      'Opciones de Venta',
                      Row(
                        children: [
                          Expanded(
                            child: _check(
                              'Vender sin inventario',
                              _venderSinInventario,
                              (v) => _venderSinInventario = v,
                            ),
                          ),
                          Expanded(
                            child: _check(
                              'Mostrar salidas detalladas en Z',
                              _mostrarSalidasZ,
                              (v) => _mostrarSalidasZ = v,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _seccion(
                      'Web',
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _check(
                              'Activar módulos web',
                              _modulosWeb,
                              (v) => _modulosWeb = v,
                            ),
                          ),
                          Expanded(
                            child: _campo(
                              'diasExpiracionPedidos',
                              'Vigencia de pedidos web (días)',
                              numerico: true,
                              requerido: true,
                              validar: (v) {
                                final n = int.tryParse((v ?? '').trim());
                                if (n == null) {
                                  return 'Debe ser un número entero.';
                                }
                                return (n < 1 || n > 365)
                                    ? 'Debe estar entre 1 y 365 días.'
                                    : null;
                              },
                              ayuda:
                                  'Aplica a los pedidos nuevos. Los pedidos existentes conservan su fecha de vencimiento. '
                                  'Las reservas vencidas se liberan según el estado del pedido y del pago.',
                            ),
                          ),
                          const Spacer(),
                        ],
                      ),
                    ),
                    _seccion(
                      'Metodo Tributario',
                      _check(
                        'Impuestos Incluídos en Precio',
                        _impuestoIncluido,
                        (v) => _impuestoIncluido = v,
                      ),
                    ),
                    _seccion(
                      '',
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Método de Actualización de Costos',
                                  style: TextStyle(fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  'Método actualización de costo',
                                  style: TextStyle(fontSize: 13.5),
                                ),
                                const SizedBox(height: 4),
                                DropdownButtonFormField<int>(
                                  initialValue: _metodoCosto,
                                  items: const [
                                    DropdownMenuItem(
                                      value: 0,
                                      child: Text('Ninguno'),
                                    ),
                                    DropdownMenuItem(
                                      value: 1,
                                      child: Text('Último costo'),
                                    ),
                                  ],
                                  onChanged: (v) =>
                                      setState(() => _metodoCosto = v ?? 0),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Opciones de Órdenes de Compra',
                                  style: TextStyle(fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 8),
                                _check(
                                  'Actualizar costo + impuesto prov. desde O.C.',
                                  _actualizarCostoOC,
                                  (v) => _actualizarCostoOC = v,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    _etiquetas(),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton(
                        onPressed: _cargando ? null : _guardar,
                        child: const Text('Guardar cambios'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _etiquetas() {
    Widget campo(_Etiq e) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(e.label, style: const TextStyle(fontSize: 13.5)),
          const SizedBox(height: 4),
          TextFormField(controller: _etiquetaCtl[e.clave]),
        ],
      ),
    );
    Widget rejilla(List<_Etiq> es) => LayoutBuilder(
      builder: (_, c) => Wrap(
        spacing: 16,
        children: [
          for (final e in es)
            SizedBox(width: (c.maxWidth - 16) / 2, child: campo(e)),
        ],
      ),
    );
    return _seccion(
      'Etiquetas personalizadas',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (final t in _tipos)
                InkWell(
                  onTap: () => _cambiarTipo(t.$1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: _tipoEtiqueta == t.$1
                              ? Tk.primario
                              : Tk.bordeSuave,
                          width: 2,
                        ),
                      ),
                    ),
                    child: Text(
                      t.$2,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: _tipoEtiqueta == t.$1
                            ? Tk.primario
                            : Tk.textoMedio,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (_tipoEtiqueta == 'A') rejilla(_sub),
          for (final g in _gruposPorTipo(_tipoEtiqueta)) ...[
            const Divider(height: 24, color: Tk.bordeSuave),
            rejilla(g),
          ],
        ],
      ),
    );
  }
}
