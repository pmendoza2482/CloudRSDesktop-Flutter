import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/dialogo.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api_base.dart' show entero;
import '../../data/articulos_repository.dart';
import '../../data/personas_repository.dart' show clavesFecha, clavesNumero;
import '../../data/catalogos_repository.dart';
import '../../data/formato.dart';
import '../../ui/catalogo/catalogo_page.dart';
import '../../ui/catalogo/catalogo_ui.dart';
import '../../ui/catalogo/personalizados.dart';
import '../shell/permisos_admin.dart';
import '../shell/shell_state.dart';
import 'articulos_tabs.dart';

const _max = (
  codigo: 50,
  descripcion: 35,
  descripcionExtendida: 120,
  subDescripcion: 45,
  unidadDeMedida: 4,
  notas: 250,
  localizacion: 50,
);

String _cantidad(double? v) => v == null
    ? '0'
    : (v == v.truncateToDouble()
          ? v.toInt().toString()
          : v.toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), ''));

String _unidades(double? r) {
  final n = r ?? 0;
  return n == 1
      ? '${_cantidad(n)} unidad reservada'
      : '${_cantidad(n)} unidades reservadas';
}

/// `ArticulosComponent`.
class ArticulosPage extends ConsumerWidget {
  const ArticulosPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(articulosRepositoryProvider);

    Future<bool> abrir(BuildContext c, int id, {required bool copia}) async {
      try {
        final d = await repo.porId(id);
        if (!c.mounted) return false;
        return await abrirModal(
          c,
          ArticuloDialog(
            id: copia ? null : id,
            detalle: d,
            esCopia: copia,
            tipo: entero(d['tipo']),
          ),
        );
      } on ApiException catch (e) {
        ref.read(avisoProvider.notifier).error(e.message);
        return false;
      }
    }

    return CatalogoPage<ArticuloItem>(
      titulo: 'Artículos',
      placeholderBusqueda: 'Código o descripción...',
      cargar: (p, f) => repo.articulos(pagina: p, filtro: f),
      idDe: (i) => i.id,
      columnas: [
        ColumnaCat<ArticuloItem>(
          titulo: 'Código',
          orden: (i) => i.codigo.toLowerCase(),
          celda: (i) => Text(
            i.codigo,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Tk.primario,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        ColumnaCat.texto<ArticuloItem>(
          'Descripción',
          (i) => i.descripcion,
          flex: 3,
        ),
        ColumnaCat<ArticuloItem>(
          titulo: 'Disponible',
          flex: 2,
          orden: (i) => i.cantidadDisponible ?? -1,
          celda: (i) {
            if (i.cantidadDisponible == null) {
              return const Text(
                'Disponibilidad no informada',
                style: TextStyle(fontSize: 12, color: Tk.textoSuave),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_cantidad(i.cantidadDisponible)),
                Text(
                  'Física: ${_cantidad(i.cantidadFisica ?? i.cantidad)} · Reservada: ${_cantidad(i.cantidadReservada ?? 0)}',
                  style: const TextStyle(fontSize: 12, color: Tk.textoSuave),
                ),
                if ((i.cantidadReservada ?? 0) > 0)
                  Text(
                    _unidades(i.cantidadReservada),
                    style: const TextStyle(fontSize: 12, color: Tk.ambarOscuro),
                  ),
              ],
            );
          },
        ),
        ColumnaCat<ArticuloItem>(
          titulo: 'Precio',
          orden: (i) => i.precio,
          celda: (i) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              border: Border.all(color: Tk.bordeSuave),
              borderRadius: BorderRadius.circular(4),
              color: const Color(0xFFF8F9FA),
            ),
            child: Text(dineroL(i.precio)),
          ),
        ),
      ],
      textoNuevo: 'Nuevo artículo',
      textoPropiedades: 'Propiedades de artículo',
      textoCopiar: 'Copiar artículo',
      textoEliminar: 'Eliminar artículo',
      permisoCrear: PermisosAdmin.articulosCrear,
      permisoEditar: PermisosAdmin.articulosEditar,
      permisoCopiar: PermisosAdmin.articulosCopiar,
      permisoEliminar: PermisosAdmin.articulosEliminar,
      nuevo: (c) async {
        final t = await showDialog<({int tipo, bool serie})>(
          context: c,
          builder: (_) => const _SeleccionTipo(),
        );
        if (t == null || !c.mounted) return false;
        return abrirModal(c, ArticuloDialog(tipo: t.tipo, serie: t.serie));
      },
      editar: (c, a) => abrir(c, a.id, copia: false),
      copiar: (c, a) => abrir(c, a.id, copia: true),
    );
  }
}

class _SeleccionTipo extends StatelessWidget {
  const _SeleccionTipo();

  @override
  Widget build(BuildContext context) => AppDialog(
    titulo: 'Seleccionar tipo de artículo',
    ancho: 460,
    onCerrar: () => Navigator.of(context).pop(),
    footer: Align(
      alignment: Alignment.centerRight,
      child: BtnSecundario(
        'Cerrar',
        onPressed: () => Navigator.of(context).pop(),
      ),
    ),
    child: Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final (t, s, n) in const [
          (0, false, 'Estándar'),
          (1, false, 'Servicio'),
          (0, true, 'Serie'),
        ])
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop((tipo: t, serie: s)),
            child: Text(n),
          ),
      ],
    ),
  );
}

/// Formulario de artículo: nuevo, propiedades o copia.
class ArticuloDialog extends ConsumerStatefulWidget {
  const ArticuloDialog({
    super.key,
    this.id,
    this.detalle,
    this.esCopia = false,
    this.tipo = 0,
    this.serie = false,
  });

  /// `null` = alta (nuevo o copia).
  final int? id;
  final Map<String, dynamic>? detalle;
  final bool esCopia;
  final int tipo;
  final bool serie;

  @override
  ConsumerState<ArticuloDialog> createState() => _ArticuloDialogState();
}

class _ArticuloDialogState extends ConsumerState<ArticuloDialog> {
  late final Map<String, dynamic> _d = widget.detalle ?? const {};
  bool get _editar => widget.id != null;
  String _s(String k) => (_d[k] ?? '').toString();
  String _m(String k, {bool vacioSiNulo = true}) {
    final v = _d[k];
    if (v is! num) return vacioSiNulo ? '' : '0.00';
    return v.toStringAsFixed(2);
  }

  String _g(String k) {
    final v = _d[k];
    if (v is! num) return '';
    return v == v.truncate() ? '${v.toInt()}' : '$v';
  }

  late int _tipo = widget.tipo;
  late bool _activo = _d['inactivo'] != true;
  late bool _enOferta = _d['enOferta'] == true;
  late bool _mostrarWeb = !widget.esCopia && _d['mostrarEnWeb'] == true;
  late bool _venderWeb = !widget.esCopia && _d['venderEnWeb'] == true;
  late bool _esSerie = _d.isNotEmpty
      ? _d['requiereSerie'] == true
      : widget.serie;
  late final _codigo = TextEditingController(
    text: widget.esCopia ? '' : _s('codigo'),
  );
  late final _descripcion = TextEditingController(text: _s('descripcion'));
  late final _descExt = TextEditingController(text: _s('descripcionExtendida'));
  late final _precio = TextEditingController(
    text: _d.isEmpty ? '0.00' : _m('precio', vacioSiNulo: false),
  );
  late final _costo = TextEditingController(
    text: _d.isEmpty ? (_tipo == 1 ? '' : '0.00') : _m('costo'),
  );
  late final _costoEnvio = TextEditingController(text: _m('costoEnvio'));
  late final _costoRep = TextEditingController(text: _m('costoReparacion'));
  late final _costoComb = TextEditingController(text: _m('costoCombustible'));
  late final _costoEmp = TextEditingController(text: _m('costoEmpaque'));
  late final _costoMon = TextEditingController(
    text: _m('costoMonedaExtranjera'),
  );
  late final _precioA = TextEditingController(text: _m('precioA'));
  late final _precioB = TextEditingController(text: _m('precioB'));
  late final _precioC = TextEditingController(text: _m('precioC'));
  late final _precioLim = TextEditingController(
    text: _m('precioLimiteInferior'),
  );
  late final _precioOferta = TextEditingController(text: _m('precioOferta'));
  late final _unidad = TextEditingController(text: _s('unidadDeMedida'));
  late final _subs = [
    for (var i = 1; i <= 4; i++)
      TextEditingController(text: _s('subDescripcion$i')),
  ];
  late final _local = TextEditingController(text: _s('localizacion'));
  late final _peso = TextEditingController(text: _g('peso'));
  late final _tara = TextEditingController(text: _g('tara'));
  late final _reorden = TextEditingController(text: _g('puntoReorden'));
  late final _reposicion = TextEditingController(text: _g('nivelReposicion'));
  late final _notas = TextEditingController(text: _s('notas'));
  late final _garantiaMeses = TextEditingController(text: _g('garantiaMeses'));
  late final _garantiaCond = TextEditingController(
    text: _s('garantiaCondiciones'),
  );
  final _nums = List.generate(5, (_) => TextEditingController());
  final _fechas = List.generate(5, (_) => TextEditingController());

  int? _impuestoId, _deptoId, _categoriaId, _proveedorId;
  late final String _imagen = _s('imagen');
  int? _mensajeId;
  String? _mensajeTexto;
  OpcionCombo? _proveedorSel;

  List<OpcionCombo> _impuestos = [], _deptos = [], _categorias = [];
  bool _guardando = false;
  bool _seguimientoCargado = true, _puedeCambiarSerie = true;
  int? _pendienteId;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _impuestoId = _intOrNull('impuestoId');
    _deptoId = _intOrNull('departamentoId');
    _categoriaId = _intOrNull('categoriaId');
    _proveedorId = _intOrNull('proveedorId');
    _mensajeId = _intOrNull('mensajeArticuloId');
    for (var i = 0; i < 5; i++) {
      _nums[i].text = _g(clavesNumero[i]);
      final f = _s(clavesFecha[i]).trim();
      _fechas[i].text = f.length >= 10 ? f.substring(0, 10) : f;
    }
    _cargarCombos();
    if (_editar) _cargarSeguimiento();
    if (_mensajeId != null) _cargarMensaje(_mensajeId!);
  }

  int? _intOrNull(String k) {
    final v = _d[k];
    final n = v == null ? null : entero(v);
    return n == null || n == 0 ? null : n;
  }

  @override
  void dispose() {
    for (final c in [
      _codigo,
      _descripcion,
      _descExt,
      _precio,
      _costo,
      _costoEnvio,
      _costoRep,
      _costoComb,
      _costoEmp,
      _costoMon,
      _precioA,
      _precioB,
      _precioC,
      _precioLim,
      _precioOferta,
      _unidad,
      ..._subs,
      _local,
      _peso,
      _tara,
      _reorden,
      _reposicion,
      _notas,
      _garantiaMeses,
      _garantiaCond,
      ..._nums,
      ..._fechas,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _cargarCombos() async {
    final repo = ref.read(articulosRepositoryProvider);
    final r = await Future.wait([
      repo.impuestosCombo(),
      repo.departamentosCombo(),
      if (_deptoId != null) repo.categoriasPorDepartamento(_deptoId!),
    ]);
    if (!mounted) return;
    setState(() {
      _impuestos = r[0];
      _deptos = r[1];
      if (r.length > 2) _categorias = r[2];
    });
    if (_proveedorId != null && !_editar) _cargarProveedor(_proveedorId!);
  }

  Future<void> _cargarProveedor(int id) async {
    final l = await ref.read(articulosRepositoryProvider).proveedoresCombo();
    final p = l.where((e) => e.id == id).firstOrNull;
    if (mounted && p != null) setState(() => _proveedorSel = p);
  }

  Future<void> _cargarMensaje(int id) async {
    try {
      final m = await ref.read(catalogosRepositoryProvider).mensajePorId(id);
      if (mounted) setState(() => _mensajeTexto = '${m.id} - ${m.titulo}');
    } on ApiException {
      // Sin etiqueta disponible: el campo mostrará solo el ID.
    }
  }

  Future<void> _cargarDepto(int? id) async {
    setState(() {
      _deptoId = id;
      _categoriaId = null;
      _categorias = [];
    });
    if (id == null) return;
    final l = await ref
        .read(articulosRepositoryProvider)
        .categoriasPorDepartamento(id);
    if (mounted && _deptoId == id) setState(() => _categorias = l);
  }

  Future<void> _cargarSeguimiento() async {
    setState(() {
      _seguimientoCargado = false;
      _puedeCambiarSerie = false;
    });
    try {
      final s = await ref
          .read(articulosRepositoryProvider)
          .seguimiento(widget.id!);
      if (!mounted) return;
      setState(() {
        _esSerie = s.requiereSerie;
        _garantiaMeses.text = s.garantiaMeses?.toString() ?? '';
        _garantiaCond.text = s.garantiaCondiciones ?? '';
        _puedeCambiarSerie = s.puedeCambiarRequiereSerie;
        _seguimientoCargado = true;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  // ---- conversiones
  double? _num(TextEditingController c) =>
      double.tryParse(c.text.trim().replaceAll(',', ''));

  String? _txt(TextEditingController c, int max) {
    final t = c.text;
    return t.length > max ? t.substring(0, max) : t;
  }

  int? _garantiaMesesVal() => int.tryParse(_garantiaMeses.text.trim());

  /// `validarGarantiaLocal` de la web.
  String? _validarGarantia() {
    final meses = _garantiaMesesVal();
    final cond = _garantiaCond.text;
    final tiene = cond.trim().isNotEmpty;
    if (cond.length > 2000) {
      return 'Las condiciones no pueden superar 2000 caracteres.';
    }
    if (!_esSerie && _garantiaMeses.text.trim().isEmpty && !tiene) return null;
    if (meses == null || meses <= 0) {
      return 'Indique una duración de garantía entera y positiva.';
    }
    if (!tiene) return 'Indique las condiciones de garantía.';
    return null;
  }

  Map<String, dynamic> _dto() {
    double z(TextEditingController c) => _num(c) ?? 0;
    double? nn(TextEditingController c) => _num(c);
    final costo = _num(_costo);
    return {
      'tipo': _tipo,
      'inactivo': !_activo,
      'estado': _editar ? (_d['estado'] ?? 'Activo') : 'Activo',
      'codigo': _txt(_codigo, _max.codigo),
      'descripcion': _txt(_descripcion, _max.descripcion),
      'descripcionExtendida': _txt(_descExt, _max.descripcionExtendida),
      'mostrarEnWeb': _mostrarWeb,
      'venderEnWeb': _venderWeb,
      'cantidad': _editar ? (_d['cantidadFisica'] ?? _d['cantidad'] ?? 0) : 0,
      'precio': _num(_precio),
      'costo': costo,
      'ultimoCosto': _editar && _d['ultimoCosto'] is num
          ? _d['ultimoCosto']
          : (costo ?? 0),
      'costoEnvio': z(_costoEnvio),
      'costoReparacion': z(_costoRep),
      'costoCombustible': z(_costoComb),
      'costoEmpaque': z(_costoEmp),
      'costoMonedaExtranjera': z(_costoMon),
      'precioA': z(_precioA),
      'precioB': z(_precioB),
      'precioC': z(_precioC),
      'precioLimiteInferior': z(_precioLim),
      for (var i = 0; i < 4; i++)
        'subDescripcion${i + 1}': _txt(_subs[i], _max.subDescripcion),
      'unidadDeMedida': _txt(_unidad, _max.unidadDeMedida),
      'imagen': _imagen,
      'notas': _txt(_notas, _max.notas),
      'mensajeArticuloId': _mensajeId,
      'localizacion': _local.text.trim().isEmpty
          ? null
          : (_local.text.trim().length > _max.localizacion
                ? _local.text.trim().substring(0, _max.localizacion)
                : _local.text.trim()),
      'peso': nn(_peso),
      'tara': nn(_tara),
      'puntoReorden': nn(_reorden),
      'nivelReposicion': nn(_reposicion),
      'departamentoId': _deptoId,
      'categoriaId': _categoriaId,
      'proveedorId': _proveedorId,
      'impuestoId': _impuestoId,
      'enOferta': _enOferta,
      'precioOferta': z(_precioOferta),
      'modificadoPor': recortar(modificadoPorActual(ref), 91),
      for (var i = 0; i < 5; i++) ...{
        clavesNumero[i]: _num(_nums[i]),
        clavesFecha[i]: _fechas[i].text.trim().isEmpty
            ? null
            : _fechas[i].text.trim(),
      },
    };
  }

  String? _validar() {
    final e = _validarGarantia();
    if (e != null) return e;
    if (_esSerie && _tipo == 1) return 'Los servicios no admiten series.';
    if (_codigo.text.trim().isEmpty) return 'Código es requerido.';
    if (_descripcion.text.trim().isEmpty) return 'Descripción es requerida.';
    if (_tipo != 1 && _num(_costo) == null) return 'Costo es requerido.';
    if (_num(_precio) == null) return 'Precio es requerido.';
    if (_enOferta) {
      final po = _num(_precioOferta);
      if (po == null || po <= 0) {
        return 'Precio de oferta debe ser mayor que cero cuando está en oferta.';
      }
      if (po >= _num(_precio)!) {
        return 'Precio de oferta no puede ser mayor o igual al precio regular.';
      }
    }
    return null;
  }

  Future<void> _configurarSeguimiento(int id) async {
    final cond = _garantiaCond.text;
    await ref
        .read(articulosRepositoryProvider)
        .configurarSeguimiento(
          id,
          requiereSerie: _esSerie,
          garantiaMeses: _garantiaMesesVal(),
          garantiaCondiciones: cond.trim().isEmpty ? null : cond,
        );
  }

  Future<void> _guardar() async {
    if (_guardando || !_seguimientoCargado) return;
    final aviso = ref.read(avisoProvider.notifier);
    // Artículo ya guardado con configuración pendiente: solo se reintenta el seguimiento.
    if (_pendienteId != null) {
      setState(() => _guardando = true);
      try {
        await _configurarSeguimiento(_pendienteId!);
        aviso.exito('Artículo y seguimiento guardados correctamente.');
        if (mounted) Navigator.of(context).pop(true);
      } on ApiException catch (e) {
        final m =
            'Artículo creado, configuración pendiente. ${e.message} Reintente sobre el artículo $_pendienteId; no se creará nuevamente.';
        setState(() => _error = m);
        aviso.error(m);
      } finally {
        if (mounted) setState(() => _guardando = false);
      }
      return;
    }
    final v = _validar();
    setState(() => _error = v ?? '');
    if (v != null) return;
    final repo = ref.read(articulosRepositoryProvider);
    final dto = _dto();
    final ok = await confirmarYGuardar(
      context,
      ref,
      titulo: _editar ? 'Actualizar artículo' : 'Crear artículo',
      mensaje: _editar
          ? 'Vas a actualizar el artículo seleccionado, ¿Deseas continuar?'
          : 'Vas a crear un nuevo artículo, ¿Deseas continuar?',
      confirmar: _editar ? 'Actualizar' : 'Guardar',
      alCambiar: (g) => mounted ? setState(() => _guardando = g) : null,
      accion: () async {
        final int id;
        if (_editar) {
          await repo.actualizar(widget.id!, dto);
          id = widget.id!;
        } else {
          id = await repo.crear(dto);
        }
        try {
          await _configurarSeguimiento(id);
        } on ApiException catch (e) {
          if (mounted) {
            setState(() {
              _pendienteId = id;
              _error = 'Artículo guardado, configuración pendiente. Guardar reintenta únicamente el seguimiento.';
            });
          }
          throw ApiException(
            'Artículo guardado, configuración pendiente. ${e.message} Reintente sobre el artículo $id; no se creará nuevamente.',
          );
        }
        return 'Artículo y seguimiento guardados correctamente.';
      },
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  // ---- widgets de apoyo
  Widget _fila(List<Widget> hijos, {int cols = 3}) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < cols; i++) ...[
          if (i > 0) const SizedBox(width: 12),
          Expanded(
            child: i < hijos.length ? hijos[i] : const SizedBox.shrink(),
          ),
        ],
      ],
    ),
  );

  Widget _dinero(String et, TextEditingController c, {bool req = false}) =>
      CampoTexto(
        etiqueta: et,
        controller: c,
        requerido: req,
        numerico: true,
        decimal: true,
        sufijo: const Padding(
          padding: EdgeInsets.only(right: 10),
          child: Text('L', style: TextStyle(color: Tk.textoSuave)),
        ),
      );

  Widget _combo(
    String et,
    int? valor,
    List<OpcionCombo> ops,
    ValueChanged<int?> alCambiar, {
    bool habilitado = true,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      EtiquetaCampo(et),
      DropdownButtonFormField<int?>(
        key: ValueKey('$et-${ops.length}-$valor'),
        initialValue: ops.any((o) => o.id == valor) ? valor : null,
        isExpanded: true,
        decoration: const InputDecoration(isDense: true),
        items: [
          const DropdownMenuItem<int?>(
            value: null,
            child: Text('Seleccione...'),
          ),
          for (final o in ops)
            DropdownMenuItem<int?>(value: o.id, child: Text(o.texto)),
        ],
        onChanged: habilitado ? alCambiar : null,
      ),
    ],
  );

  // ---- pestañas
  Widget _general() {
    final inv = _tipo != 1;
    final disp = _d['cantidadDisponible'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SeccionForm(
          'Artículo',
          child: Column(
            children: [
              _fila([
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const EtiquetaCampo('Tipo'),
                    DropdownButtonFormField<int>(
                      initialValue: _tipo,
                      isExpanded: true,
                      decoration: InputDecoration(
                        isDense: true,
                        filled: _editar,
                        fillColor: const Color(0xFFF1F3F6),
                      ),
                      items: const [
                        DropdownMenuItem(value: 0, child: Text('Estándar')),
                        DropdownMenuItem(value: 1, child: Text('Servicio')),
                        DropdownMenuItem(value: 2, child: Text('Avanzado')),
                      ],
                      onChanged: _editar
                          ? null
                          : (v) => setState(() => _tipo = v ?? 0),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 22),
                  child: CasillaForm(
                    'Activo',
                    valor: _activo,
                    onCambio: (v) => setState(() => _activo = v),
                  ),
                ),
                CampoTexto(
                  etiqueta: 'Código',
                  controller: _codigo,
                  requerido: true,
                  maxLength: _max.codigo,
                ),
              ]),
              _fila([
                CampoTexto(
                  etiqueta: 'Descripción extendida',
                  controller: _descExt,
                  maxLength: _max.descripcionExtendida,
                  lineas: 2,
                ),
              ], cols: 1),
              _fila([
                CampoTexto(
                  etiqueta: 'Descripción',
                  controller: _descripcion,
                  requerido: true,
                  maxLength: _max.descripcion,
                ),
                _combo(
                  'Impuesto',
                  _impuestoId,
                  _impuestos,
                  (v) => setState(() => _impuestoId = v),
                ),
              ], cols: 3),
              _fila([
                _combo('Departamento', _deptoId, _deptos, _cargarDepto),
                _combo(
                  'Categoría',
                  _categoriaId,
                  _categorias,
                  (v) => setState(() => _categoriaId = v),
                  habilitado: _deptoId != null,
                ),
              ]),
            ],
          ),
        ),
        SeccionForm(
          'Precios y costos',
          child: Column(
            children: [
              _fila([
                _dinero('Precio', _precio, req: true),
                _dinero('Costo', _costo, req: _tipo != 1),
              ]),
              if (_tipo == 2)
                _fila([
                  _dinero('Costo envío', _costoEnvio),
                  _dinero('Costo reparación', _costoRep),
                  _dinero('Costo combustible', _costoComb),
                  _dinero('Costo empaque', _costoEmp),
                  _dinero('Costo moneda extranjera', _costoMon),
                ], cols: 3),
              _fila([
                _dinero('Precio A', _precioA),
                _dinero('Precio B', _precioB),
                _dinero('Precio C', _precioC),
              ]),
              _fila([_dinero('Precio límite inferior', _precioLim)]),
            ],
          ),
        ),
        SeccionForm(
          'Precio de oferta',
          child: _fila([
            Padding(
              padding: const EdgeInsets.only(top: 22),
              child: CasillaForm(
                'En oferta',
                valor: _enOferta,
                onCambio: (v) => setState(() => _enOferta = v),
              ),
            ),
            CampoTexto(
              etiqueta: 'Precio de oferta',
              controller: _precioOferta,
              requerido: _enOferta,
              numerico: true,
              decimal: true,
              soloLectura: !_enOferta,
            ),
          ], cols: 3),
        ),
        if (inv)
          SeccionForm(
            'Inventario',
            child: Column(
              children: [
                _fila([
                  CampoLectura(
                    'Existencia física',
                    _cantidad(
                      _editar
                          ? ((_d['cantidadFisica'] ?? _d['cantidad']) as num?)
                                ?.toDouble()
                          : 0,
                    ),
                  ),
                  if (_editar)
                    Padding(
                      padding: const EdgeInsets.only(top: 22),
                      child: disp == null
                          ? const Text(
                              'Disponibilidad no informada',
                              style: TextStyle(color: Tk.textoSuave),
                            )
                          : Text(
                              'Reservadas: ${_cantidad((_d['cantidadReservada'] as num?)?.toDouble())}   '
                              'Disponibles: ${_cantidad((disp as num).toDouble())}'
                              '${((_d['cantidadReservada'] as num?) ?? 0) > 0 ? '\nIncluye ${_unidades((_d['cantidadReservada'] as num?)?.toDouble())} por pedidos web.' : ''}',
                              style: const TextStyle(fontSize: 13),
                            ),
                    ),
                ], cols: 2),
                _fila([
                  const CampoLectura('Cantidad en OC', '0'),
                  const CampoLectura('Cantidad en IT', '0'),
                  const CampoLectura('Cantidad en ST', '0'),
                ]),
              ],
            ),
          ),
        SeccionForm(
          'Historico',
          child: _fila([
            if (inv)
              CampoLectura(
                'Último costo',
                _editar && _d['ultimoCosto'] is num
                    ? (_d['ultimoCosto'] as num).toStringAsFixed(2)
                    : '',
              ),
            CampoLectura('Fecha creación', _fechaDet('fechaCreacion')),
            CampoLectura('Fecha compra', _fechaDet('fechaCompra')),
            CampoLectura('Última venta', _fechaDet('ultimaVenta')),
            CampoLectura(
              'Última actualización',
              _fechaDet('ultimaActualizacion'),
            ),
          ], cols: 3),
        ),
      ],
    );
  }

  String _fechaDet(String k) {
    if (!_editar) return '';
    return fechaHoraPlana(DateTime.tryParse(_s(k)));
  }

  Widget _serie(TextEditingController? _) {
    final lector = !_seguimientoCargado || _guardando;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'El control por serie solo puede cambiarse cuando el backend lo autorice. '
          'La garantía se inicia al entregar al cliente, no al recibir mercancía.',
          style: TextStyle(fontSize: 13, color: Tk.textoSuave),
        ),
        const SizedBox(height: 8),
        CasillaForm(
          'Requiere serie por unidad',
          valor: _esSerie,
          onCambio: lector || !_puedeCambiarSerie || _tipo == 1
              ? null
              : (v) => setState(() => _esSerie = v),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: 260,
          child: CampoTexto(
            etiqueta: 'Garantía (meses)',
            controller: _garantiaMeses,
            requerido: _esSerie,
            numerico: true,
            soloLectura: lector,
          ),
        ),
        const SizedBox(height: 10),
        CampoTexto(
          etiqueta: 'Condiciones de garantía',
          controller: _garantiaCond,
          requerido: _esSerie,
          maxLength: 2000,
          lineas: 3,
          soloLectura: lector,
        ),
        if (_validarGarantia() != null)
          Text(
            _validarGarantia()!,
            style: const TextStyle(color: Tk.peligro, fontSize: 13),
          ),
        if (!_seguimientoCargado && _editar)
          TextButton(
            onPressed: _cargarSeguimiento,
            child: const Text('Reintentar consulta de seguimiento'),
          ),
        if (_esSerie)
          const AlertaCat(
            'La existencia de unidades con serie se actualizará solo mediante movimientos, no por edición directa.',
            tipo: 'info',
          ),
        const SizedBox(height: 14),
        SeriesArticuloTab(articuloId: widget.id),
      ],
    );
  }

  Widget _proveedores() {
    if (_editar) return ProveedoresArticuloTab(articuloId: widget.id!);
    final p = _proveedorSel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Proveedor del artículo',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            FilledButton(
              onPressed: () async {
                final o = await seleccionarProveedor(context);
                if (o == null || !mounted) return;
                setState(() {
                  _proveedorSel = o;
                  _proveedorId = o.id;
                });
              },
              child: const Text('Seleccionar proveedor'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (p == null)
          const Text(
            'No hay proveedor seleccionado.',
            style: TextStyle(color: Tk.textoSuave),
          )
        else
          TablaSimple(
            encabezados: const ['ID', 'Nombres', 'Costo', ''],
            flex: const [1, 4, 2, 1],
            filas: [
              [
                Text('${p.id}'),
                Text(p.texto, overflow: TextOverflow.ellipsis),
                _dinero('', _costo),
                TextButton(
                  onPressed: () => setState(() {
                    _proveedorSel = null;
                    _proveedorId = null;
                  }),
                  child: const Text('Quitar'),
                ),
              ],
            ],
          ),
      ],
    );
  }

  Widget _adicional(Map<String, String> et) {
    String l(String k, String def) => et[k] ?? def;
    Widget grupo(List<Widget> c) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [for (final w in c) SizedBox(width: 280, child: w)],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        grupo([
          if (_tipo != 1)
            CampoTexto(
              etiqueta: 'Unidad de medida',
              controller: _unidad,
              maxLength: _max.unidadDeMedida,
            ),
          for (var i = 0; i < 4; i++)
            CampoTexto(
              etiqueta: l(
                'SUBDESCRIPCION${i + 1}_LABEL',
                'SubDescripción ${i + 1}',
              ),
              controller: _subs[i],
              maxLength: _max.subDescripcion,
            ),
        ]),
        grupo([
          for (var i = 0; i < 5; i++)
            CampoTexto(
              etiqueta: l(
                'NUMEROPERSONALIZADO${i + 1}_LABEL',
                'Número personalizado ${i + 1}',
              ),
              controller: _nums[i],
              numerico: true,
              decimal: true,
            ),
        ]),
        grupo([
          for (var i = 0; i < 5; i++)
            CampoFecha(
              etiqueta: l(
                'FECHAPERSONALIZADA${i + 1}_LABEL',
                'Fecha personalizada ${i + 1}',
              ),
              controller: _fechas[i],
            ),
        ]),
      ],
    );
  }

  Widget _especial() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _fila([
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const EtiquetaCampo('Mensaje del artículo'),
            Row(
              children: [
                Expanded(
                  child: CampoLectura(
                    '',
                    _mensajeId == null
                        ? ''
                        : (_mensajeTexto ?? 'ID: $_mensajeId'),
                  ),
                ),
                IconButton(
                  tooltip: 'Seleccionar mensaje',
                  icon: const Icon(Icons.search, size: 18),
                  onPressed: () async {
                    final m = await seleccionarMensaje(context);
                    if (m == null || !mounted) return;
                    setState(() {
                      _mensajeId = m.id;
                      _mensajeTexto = '${m.id} - ${m.titulo}';
                    });
                  },
                ),
                IconButton(
                  tooltip: 'Quitar mensaje',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: _mensajeId == null
                      ? null
                      : () => setState(() {
                          _mensajeId = null;
                          _mensajeTexto = null;
                        }),
                ),
              ],
            ),
          ],
        ),
        CampoTexto(
          etiqueta: 'Localización',
          controller: _local,
          maxLength: _max.localizacion,
        ),
      ], cols: 2),
      _fila([
        CampoTexto(
          etiqueta: 'Peso',
          controller: _peso,
          numerico: true,
          decimal: true,
        ),
        CampoTexto(
          etiqueta: 'Tara',
          controller: _tara,
          numerico: true,
          decimal: true,
        ),
      ], cols: 2),
      _fila([
        CampoTexto(
          etiqueta: 'Punto de reorden',
          controller: _reorden,
          numerico: true,
          decimal: true,
        ),
        CampoTexto(
          etiqueta: 'Nivel de reposición',
          controller: _reposicion,
          numerico: true,
          decimal: true,
        ),
      ], cols: 2),
      _fila([
        CampoTexto(
          etiqueta: 'Notas',
          controller: _notas,
          maxLength: _max.notas,
          lineas: 6,
        ),
      ], cols: 1),
    ],
  );

  Widget _web() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SeccionForm(
        'Web',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CasillaForm(
              'Mostrar en Web',
              valor: _mostrarWeb,
              onCambio: (v) => setState(() => _mostrarWeb = v),
            ),
            CasillaForm(
              'Vender en Web',
              valor: _venderWeb,
              onCambio: _seguimientoCargado
                  ? (v) => setState(() => _venderWeb = v)
                  : null,
            ),
            const SizedBox(height: 10),
            CampoLectura(
              'Ruta de la imagen',
              _imagen.isEmpty ? 'Sin imagen' : _imagen,
            ),
            const Text(
              'La carga de imágenes se realiza desde la versión web.',
              style: TextStyle(fontSize: 12, color: Tk.textoSuave),
            ),
          ],
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final etiquetas =
        ref.watch(etiquetasArticuloProvider).value ?? const <String, String>{};
    final web = ref.watch(modulosWebActivosProvider);
    final tabs = <(String, Widget Function())>[
      ('General', _general),
      if (_esSerie) ('Serie y garantía', () => _serie(null)),
      ('Proveedores', _proveedores),
      ('Adicional', () => _adicional(etiquetas)),
      ('Especial', _especial),
      ('Movimientos', () => MovimientosArticuloTab(articuloId: widget.id)),
      if (web) ('Web', _web),
    ];
    final tipoTxt = _esSerie
        ? 'Serie'
        : switch (_tipo) {
            1 => 'Servicio',
            2 => 'Avanzado',
            _ => 'Estándar',
          };
    return ModalCatalogo(
      titulo: _editar
          ? 'Propiedades del artículo ($tipoTxt)'
          : '${widget.esCopia ? 'Copiar' : 'Nuevo'} artículo ($tipoTxt)',
      guardarTexto: _editar ? 'Actualizar' : 'Guardar',
      guardando: _guardando,
      onGuardar: _guardar,
      ancho: 1000,
      resultadoAlCerrar: () => _pendienteId != null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_error.isNotEmpty) AlertaCat(_error),
          PestanasForm(
            etiquetas: [for (final t in tabs) t.$1],
            cuerpo: (i) => tabs[i.clamp(0, tabs.length - 1)].$2(),
          ),
        ],
      ),
    );
  }
}
