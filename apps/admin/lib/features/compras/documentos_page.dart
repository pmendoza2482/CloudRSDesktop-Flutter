import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/avisos_host.dart';
import 'package:cloudrs_core/ui/dialogo.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../../data/articulos_repository.dart';
import '../../data/compras_repository.dart';
import '../../data/formato.dart';
import '../../ui/catalogo/catalogo_page.dart';
import '../../ui/catalogo/catalogo_ui.dart';
import '../articulos/articulos_tabs.dart';
import '../dashboard/avisos_state.dart';
import '../shell/permisos_admin.dart';
import '../shell/shell_state.dart';
import 'recepcion_dialog.dart';
import 'series_local.dart';

const _maxTitulo = 50, _maxNotas = 120;

typedef _Permisos = ({
  String crear,
  String editar,
  String eliminar,
  String recibir,
});

_Permisos _permisosDe(int tipo) => switch (tipo) {
  2 => (
    crear: PermisosAdmin.ingresosCrear,
    editar: PermisosAdmin.ingresosEditar,
    eliminar: PermisosAdmin.ingresosEliminar,
    recibir: PermisosAdmin.ingresosRecibir,
  ),
  3 => (
    crear: PermisosAdmin.salidasCrear,
    editar: PermisosAdmin.salidasEditar,
    eliminar: PermisosAdmin.salidasEliminar,
    recibir: PermisosAdmin.salidasRecibir,
  ),
  _ => (
    crear: PermisosAdmin.comprasCrear,
    editar: PermisosAdmin.comprasEditar,
    eliminar: PermisosAdmin.comprasEliminar,
    recibir: PermisosAdmin.comprasRecibir,
  ),
};

String tituloDocumentos(int tipo) =>
    tipo == 2 ? 'Ingresos' : (tipo == 3 ? 'Salidas' : 'Compras');

String tipoDocumentoTexto(int tipo) =>
    tipo == 2 ? 'Ingreso' : (tipo == 3 ? 'Salida' : 'Compra');

/// `ComprasComponent`: listado de Compras (tipo 0), Ingresos (2) y Salidas (3).
class DocumentosPage extends ConsumerStatefulWidget {
  const DocumentosPage({super.key, required this.tipo});
  final int tipo;

  @override
  ConsumerState<DocumentosPage> createState() => _DocumentosPageState();
}

class _DocumentosPageState extends ConsumerState<DocumentosPage> {
  final _recarga = ValueNotifier<int>(0);
  int _estado = 0;

  @override
  void dispose() {
    _recarga.dispose();
    super.dispose();
  }

  Future<bool> _abrirEditar(BuildContext c, DocumentoItem d) async {
    final repo = ref.read(comprasRepositoryProvider);
    final aviso = ref.read(avisoProvider.notifier);
    try {
      final saldo = await repo.recepcionPendiente(d.id);
      if (!c.mounted) return false;
      final datos = await repo.porId(d.id);
      if (!c.mounted) return false;
      return await abrirModal(
        c,
        DocumentoDialog(
          tipo: widget.tipo,
          id: d.id,
          detalle: datos,
          editable: saldo.editable,
        ),
      );
    } on ApiException catch (e) {
      aviso.error(e.message);
      return false;
    }
  }

  Future<void> _recibir(BuildContext c, DocumentoItem d) async {
    if (d.estado != 0) {
      ref
          .read(avisoProvider.notifier)
          .error('Solo se pueden recibir órdenes que estén en estado Abierta.');
      return;
    }
    final ok = await showDialog<bool>(
      context: c,
      barrierDismissible: false,
      builder: (_) => RecepcionDialog(compraId: d.id, tipo: widget.tipo),
    );
    if (ok == true) {
      ref.read(avisosNotifierProvider.notifier).refrescar();
      _recarga.value++;
    }
  }

  Widget _selectorEstado() => PopupMenuButton<int>(
    tooltip: 'Estado',
    onSelected: (v) {
      if (v == _estado) return;
      setState(() => _estado = v);
      _recarga.value++;
    },
    itemBuilder: (_) => [
      for (final (v, t, ic) in const [
        (0, 'Abiertas', FontAwesomeIcons.file),
        (1, 'Cerradas', FontAwesomeIcons.solidFile),
      ])
        PopupMenuItem(
          value: v,
          child: Row(
            children: [
              FaIcon(
                ic,
                size: 14,
                color: v == 0 ? Tk.textoSuave : Tk.ambarOscuro,
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(t)),
              if (_estado == v)
                const FaIcon(FontAwesomeIcons.check, size: 13, color: Tk.verde),
            ],
          ),
        ),
    ],
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        border: Border.all(color: Tk.textoSuave),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FaIcon(
            _estado == 0 ? FontAwesomeIcons.file : FontAwesomeIcons.solidFile,
            size: 14,
            color: _estado == 0 ? Tk.textoSuave : Tk.ambarOscuro,
          ),
          const SizedBox(width: 8),
          Text(_estado == 0 ? 'Abiertas' : 'Cerradas'),
          const SizedBox(width: 8),
          const FaIcon(FontAwesomeIcons.caretDown, size: 12),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(comprasRepositoryProvider);
    final p = _permisosDe(widget.tipo);
    final titulo = tituloDocumentos(widget.tipo);
    return CatalogoPage<DocumentoItem>(
      key: ValueKey('docs-${widget.tipo}'),
      titulo: titulo,
      placeholderBusqueda: 'No. transacción (p.ej. PO00001)',
      cargar: (pg, f) => repo.documentos(
        tipo: widget.tipo,
        estado: _estado,
        pagina: pg,
        filtro: f,
      ),
      recargar: _recarga,
      filtroExtra: _selectorEstado(),
      idDe: (i) => i.id,
      columnas: [
        ColumnaCat.texto<DocumentoItem>('Transacción', (i) => i.numero),
        ColumnaCat<DocumentoItem>(
          titulo: 'Estado',
          orden: (i) => i.estado,
          celda: (i) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FaIcon(
                i.estado == 0
                    ? FontAwesomeIcons.file
                    : FontAwesomeIcons.solidFile,
                size: 13,
                color: i.estado == 0 ? Tk.textoSuave : Tk.texto,
              ),
              const SizedBox(width: 8),
              Text(
                i.estado == 0
                    ? 'Abierta'
                    : (i.estado == 1 ? 'Cerrada' : '${i.estado}'),
              ),
            ],
          ),
        ),
        ColumnaCat.texto<DocumentoItem>(
          'Desde',
          (i) => (i.desde ?? '').isEmpty ? '-' : i.desde!,
        ),
        ColumnaCat.texto<DocumentoItem>(
          'Enviar a',
          (i) => (i.enviarA ?? '').isEmpty ? '-' : i.enviarA!,
        ),
      ],
      textoNuevo: 'Nuevo',
      textoPropiedades: 'Propiedades — $titulo',
      textoEliminar: 'Eliminar — $titulo',
      permisoCrear: p.crear,
      permisoEditar: p.editar,
      permisoEliminar: p.eliminar,
      nuevo: (c) => abrirModal(c, DocumentoDialog(tipo: widget.tipo)),
      editar: _abrirEditar,
      extras: (sel, items, _) {
        final modo = ref.watch(modoSeguridadProvider);
        if (!modo && !(sel != null && _estado == 0 && items.isNotEmpty)) {
          return const [];
        }
        return [
          const SepBarra(),
          BotonBarra(
            icono: FontAwesomeIcons.boxOpen,
            texto: 'Recibir orden',
            colorIcono: Tk.verde,
            onPressed: sel == null ? null : () => _recibir(context, sel),
            permiso: p.recibir,
            tituloPermiso: 'Recibir orden — $titulo',
          ),
        ];
      },
    );
  }
}

// ---------------------------------------------------------------- diálogo

class DocumentoDialog extends ConsumerStatefulWidget {
  const DocumentoDialog({
    super.key,
    required this.tipo,
    this.id,
    this.detalle,
    this.editable = true,
  });
  final int tipo;
  final int? id;
  final Map<String, dynamic>? detalle;

  /// En propiedades: `false` si ya recibió mercancía o está cerrada (solo lectura).
  final bool editable;

  @override
  ConsumerState<DocumentoDialog> createState() => _DocumentoDialogState();
}

class _DocumentoDialogState extends ConsumerState<DocumentoDialog> {
  late final Map<String, dynamic> _d = widget.detalle ?? const {};
  bool get _editar => widget.id != null;
  bool get _soloLectura => _editar && !widget.editable;
  String _s(String k) => (_d[k] ?? '').toString();

  late final _enviarA = TextEditingController();
  late final _titulo = TextEditingController(text: _s('titulo'));
  late final _notas = TextEditingController(text: _s('notas'));
  late final _fecha = TextEditingController();
  final _codigo = TextEditingController();
  late final _numero = TextEditingController(text: _s('transaccionNumero'));
  int? _proveedorId;
  List<OpcionCombo> _proveedores = [];
  final List<DetalleDoc> _detalles = [];
  bool _guardando = false, _validando = false, _buscando = false;

  @override
  void initState() {
    super.initState();
    _proveedorId = _d['proveedorId'] == null
        ? null
        : entero2(_d['proveedorId']);
    final hoy = DateTime.now();
    String ymdLocal(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final f = _s('fechaTransaccion');
    _fecha.text = f.length >= 10 ? f.substring(0, 10) : ymdLocal(hoy);
    _enviarA.text = _editar
        ? (_s('enviarA').isEmpty ? _tienda : _s('enviarA'))
        : _tienda;
    for (final x in (_d['detalles'] as List? ?? const []).whereType<Map>()) {
      _detalles.add(
        DetalleDoc(
          id: x['id'] == null ? null : entero2(x['id']),
          articuloId: entero2(x['articuloId']),
          codigo: x['codigo'] as String?,
          descripcion: (x['descripcionArticulo'] ?? '').toString(),
          cantidad: (x['cantidadOrdenada'] as num?)?.toDouble() ?? 0,
          costo: (x['precio'] as num?)?.toDouble() ?? 0,
          tasa: (x['tasaImpositiva'] as num?)?.toDouble() ?? 0,
          movimientoCapitalId: x['movimientoCapitalId'] == null
              ? null
              : entero2(x['movimientoCapitalId']),
        ),
      );
    }
    ref
        .read(articulosRepositoryProvider)
        .proveedoresCombo()
        .then((l) => mounted ? setState(() => _proveedores = l) : null);
  }

  int entero2(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

  String get _tienda {
    final t = ref.read(tiendaNombreProvider);
    return t.isEmpty ? 'Tienda1, SA DE CV' : t;
  }

  @override
  void dispose() {
    for (final c in [_enviarA, _titulo, _notas, _fecha, _codigo, _numero]) {
      c.dispose();
    }
    super.dispose();
  }

  double get _subtotal => _detalles.fold(0, (a, d) => a + d.importe);
  double get _impuestos => _detalles.fold(0, (a, d) => a + d.impuesto);

  String? _nombreProveedor() =>
      _proveedores.where((p) => p.id == _proveedorId).firstOrNull?.texto;

  // ---- agregar artículos
  Future<void> _agregarPorCodigo([String? codigoDado]) async {
    final aviso = ref.read(avisoProvider.notifier);
    if (_proveedorId == null) {
      aviso.error('Tiene que seleccionar un proveedor');
      return;
    }
    final codigo = (codigoDado ?? _codigo.text).trim();
    if (codigo.isEmpty) return;
    setState(() => _buscando = true);
    try {
      final r = await ref
          .read(comprasRepositoryProvider)
          .proveedorArticulo(codigo, _proveedorId!);
      if (!mounted) return;
      final nuevo = r.data;
      if (nuevo == null) {
        await _info(r.mensaje ?? 'El artículo no existe en la base de datos.');
        _codigo.clear();
        return;
      }
      void agregar() {
        setState(() {
          final i = _detalles.indexWhere(
            (d) => d.articuloId == nuevo.articuloId,
          );
          if (i >= 0) {
            _detalles[i] = nuevo;
          } else {
            _detalles.add(nuevo);
          }
        });
        _codigo.clear();
      }

      if (r.perteneceProveedor) {
        agregar();
      } else {
        final ok = await confirmarDialogo(
          context,
          titulo: 'Artículo',
          mensaje: 'El artículo no está asociado al proveedor seleccionado.\n\n¿Desea agregar el artículo de todos modos?',
        );
        if (ok) agregar();
      }
    } on ApiException catch (e) {
      if (mounted) {
        await _info(e.message);
        _codigo.clear();
      }
    } finally {
      if (mounted) setState(() => _buscando = false);
    }
  }

  Future<void> _info(String m) => showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      content: Text(m),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Aceptar'),
        ),
      ],
    ),
  );

  Future<void> _buscarArticulo() async {
    if (_proveedorId == null) {
      ref
          .read(avisoProvider.notifier)
          .error('Debe seleccionar un proveedor antes de buscar artículos.');
      return;
    }
    final a = await showDialog<ArticuloItem>(
      context: context,
      builder: (_) => const BuscarArticuloDialog(),
    );
    if (a != null && mounted) {
      _codigo.text = a.codigo;
      await _agregarPorCodigo(a.codigo);
    }
  }

  Future<void> _quitar(DetalleDoc d) async {
    final ok = await confirmarDialogo(
      context,
      titulo: 'Quitar artículo',
      mensaje: 'Vas a quitar este artículo de la orden de compra. ¿Deseas continuar?',
    );
    if (ok && mounted) setState(() => _detalles.remove(d));
  }

  // ---- guardado
  /// `validarDetallesOrden`: consulta el seguimiento de cada artículo antes de guardar.
  Future<bool> _validarDetalles() async {
    final aviso = ref.read(avisoProvider.notifier);
    if (_detalles.isEmpty) {
      aviso.error('Agregue al menos un artículo.');
      return false;
    }
    setState(() => _validando = true);
    try {
      final repo = ref.read(articulosRepositoryProvider);
      for (final d in _detalles) {
        final s = await repo.seguimiento(d.articuloId);
        final g = validarGarantia(
          requiereSerie: s.requiereSerie,
          meses: s.garantiaMeses,
          condiciones: s.garantiaCondiciones ?? '',
        );
        if (g != null) {
          aviso.error(
            'Configure el artículo antes de agregarlo a documentos. $g',
          );
          return false;
        }
        d.requiereSerie = s.requiereSerie;
        if (s.requiereSerie &&
            (widget.tipo == 3 || d.cantidad != d.cantidad.truncateToDouble())) {
          aviso.error(
            'Los serializados admiten compras e ingresos con cantidades enteras; no admiten salidas.',
          );
          return false;
        }
        if (!d.cantidad.isFinite || d.cantidad <= 0) {
          aviso.error('Ingrese cantidades positivas.');
          return false;
        }
      }
      return true;
    } on ApiException catch (e) {
      aviso.error(e.message);
      return false;
    } finally {
      if (mounted) setState(() => _validando = false);
    }
  }

  String _recortar(String v, int max) =>
      v.length > max ? v.substring(0, max) : v;

  Future<void> _guardar() async {
    if (_guardando || _validando) return;
    if (!await _validarDetalles() || !mounted) return;
    final repo = ref.read(comprasRepositoryProvider);
    final partes = _fecha.text.split('-');
    final fecha = partes.length == 3
        ? DateTime.utc(
            int.tryParse(partes[0]) ?? DateTime.now().year,
            int.tryParse(partes[1]) ?? 1,
            int.tryParse(partes[2]) ?? 1,
          )
        : DateTime.now().toUtc();
    final dto = <String, dynamic>{
      'tipo': widget.tipo,
      'estado': _editar ? (_d['estado'] ?? 0) : 0,
      'titulo': _recortar(_titulo.text, _maxTitulo).isEmpty
          ? null
          : _recortar(_titulo.text, _maxTitulo),
      'notas': _recortar(_notas.text, _maxNotas).isEmpty
          ? null
          : _recortar(_notas.text, _maxNotas),
      'proveedorId': _proveedorId,
      'desde': _editar ? _d['desde'] : _nombreProveedor(),
      'enviarA': _enviarA.text.isEmpty ? null : _enviarA.text,
      'modificadoPor': modificadoPorActual(ref),
      'fechaTransaccion': fecha.toIso8601String(),
      if (!_editar) 'fechaCreacion': DateTime.now().toUtc().toIso8601String(),
      'detalles': [
        for (final d in _detalles)
          {
            if (_editar) 'id': d.id ?? 0,
            'descripcionArticulo': d.descripcion,
            'cantidadOrdenada': d.cantidad,
            'cantidadRecibida': 0,
            'precio': d.costo,
            'tasaImpositiva': d.tasa,
            'articuloId': d.articuloId,
            'movimientoCapitalId': _editar ? d.movimientoCapitalId : 0,
            if (_editar) 'transaccionInventarioId': widget.id,
          },
      ],
    };
    final ok = await confirmarYGuardar(
      context,
      ref,
      titulo: _editar ? 'Actualizar orden' : 'Crear orden de compra',
      mensaje: _editar
          ? 'Vas a actualizar la orden de compra, ¿Deseas continuar?'
          : 'Se creará la orden de compra. ¿Desea continuar?',
      confirmar: _editar ? 'Actualizar' : 'Crear Orden',
      alCambiar: (g) => mounted ? setState(() => _guardando = g) : null,
      accion: () async {
        if (_editar) {
          // Revalida que siga editable (no se recibió mercancía mientras tanto).
          final s = await repo.recepcionPendiente(widget.id!);
          if (!s.editable) {
            throw ApiException(
              'La compra ya recibió mercancía y no puede editarse.',
            );
          }
          await repo.editar(widget.id!, dto);
          return 'La orden de compra fue actualizada con éxito.';
        }
        await repo.crear(dto);
        return 'La orden de compra fue generada con éxito.';
      },
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  // ---- UI
  Widget _fila(List<Widget> hijos) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < hijos.length; i++) ...[
          if (i > 0) const SizedBox(width: 12),
          Expanded(child: hijos[i]),
        ],
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final tipoTxt = tipoDocumentoTexto(widget.tipo);
    final lectura = _soloLectura;
    return ModalCatalogo(
      titulo: _editar ? 'Propiedades — $tipoTxt' : 'Nuevo — $tipoTxt',
      guardarTexto: _editar ? 'Actualizar' : 'Guardar',
      guardando: _guardando || _validando,
      soloCerrar: lectura,
      onGuardar: _guardar,
      ancho: 1000,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (lectura)
            const AlertaCat(
              'La orden ya no es editable (cerrada o con mercancía recibida). Solo lectura.',
              tipo: 'info',
            ),
          CampoTexto(
            etiqueta: 'Enviar a',
            controller: _enviarA,
            soloLectura: lectura,
          ),
          const SizedBox(height: 10),
          SeccionForm(
            'General',
            child: Column(
              children: [
                _fila([
                  CampoTexto(
                    etiqueta: 'Transacción',
                    controller: _numero,
                    soloLectura: true,
                    hint: 'PO00001',
                  ),
                  CampoLectura('Tipo', tipoTxt),
                  const CampoLectura('Estado', 'Abierta'),
                ]),
                _fila([
                  CampoTexto(
                    etiqueta: 'Título',
                    controller: _titulo,
                    maxLength: _maxTitulo,
                    soloLectura: lectura,
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const EtiquetaCampo('Proveedor'),
                      DropdownButtonFormField<int?>(
                        key: ValueKey(
                          'prov-${_proveedores.length}-$_proveedorId',
                        ),
                        initialValue:
                            _proveedores.any((p) => p.id == _proveedorId)
                            ? _proveedorId
                            : null,
                        isExpanded: true,
                        decoration: const InputDecoration(isDense: true),
                        items: [
                          const DropdownMenuItem<int?>(
                            value: null,
                            child: Text('Seleccione un proveedor'),
                          ),
                          for (final p in _proveedores)
                            DropdownMenuItem<int?>(
                              value: p.id,
                              child: Text(p.texto),
                            ),
                        ],
                        onChanged: lectura
                            ? null
                            : (v) => setState(() => _proveedorId = v),
                      ),
                    ],
                  ),
                  lectura
                      ? CampoLectura('Fecha de transacción', _fecha.text)
                      : CampoFecha(
                          etiqueta: 'Fecha de transacción',
                          controller: _fecha,
                        ),
                ]),
                _fila([
                  CampoTexto(
                    etiqueta: 'Notas',
                    controller: _notas,
                    maxLength: _maxNotas,
                    lineas: 3,
                    soloLectura: lectura,
                  ),
                ]),
              ],
            ),
          ),
          SeccionForm(
            'Detalles',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!lectura) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: CampoTexto(
                          etiqueta: 'Código de artículo',
                          controller: _codigo,
                          hint: 'Ingrese un código y presione Enter...',
                          onEnviar: _buscando
                              ? null
                              : (_) => _agregarPorCodigo(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Buscar artículo',
                        icon: const FaIcon(
                          FontAwesomeIcons.magnifyingGlass,
                          size: 15,
                        ),
                        onPressed: _buscando ? null : _buscarArticulo,
                      ),
                    ],
                  ),
                  if (_proveedorId == null)
                    const Text(
                      'Tiene que seleccionar un proveedor',
                      style: TextStyle(color: Tk.peligro, fontSize: 13),
                    ),
                  const SizedBox(height: 8),
                ],
                if (_detalles.isEmpty)
                  const Text(
                    'No hay artículos en el documento.',
                    style: TextStyle(color: Tk.textoSuave),
                  )
                else
                  _tablaDetalles(lectura),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: SizedBox(
                    width: 300,
                    child: Column(
                      children: [
                        _total('Subtotal', _subtotal),
                        _total('Impuestos', _impuestos),
                        _total('Total', _subtotal + _impuestos, negrita: true),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _total(String t, double v, {bool negrita = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Expanded(
          child: Text(
            t,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontWeight: negrita ? FontWeight.w700 : null,
              color: negrita ? Tk.texto : Tk.textoSuave,
            ),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 130,
          child: Text(
            dineroL(v),
            textAlign: TextAlign.right,
            style: TextStyle(fontWeight: negrita ? FontWeight.w700 : null),
          ),
        ),
      ],
    ),
  );

  Widget _tablaDetalles(bool lectura) {
    Widget enc(String t, {int flex = 1, bool der = false}) => Expanded(
      flex: flex,
      child: Text(
        t,
        textAlign: der ? TextAlign.right : TextAlign.left,
        style: const TextStyle(fontSize: 12.5, color: Tk.textoSuave),
      ),
    );
    return Container(
      decoration: BoxDecoration(border: Border.all(color: Tk.bordeSuave)),
      child: Column(
        children: [
          Container(
            color: const Color(0xFFF1F3F6),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                enc('Código'),
                enc('Descripción', flex: 3),
                enc('Ctd Ord', flex: 2, der: true),
                enc('Costo', flex: 2, der: true),
                enc('Importe', flex: 2, der: true),
                enc('% Imp.', flex: 2, der: true),
                enc('Impuesto', flex: 2, der: true),
                const SizedBox(width: 44),
              ],
            ),
          ),
          for (final d in _detalles)
            _FilaDetalle(
              key: ObjectKey(d),
              d: d,
              lectura: lectura,
              alCambiar: () => setState(() {}),
              alQuitar: () => _quitar(d),
            ),
        ],
      ),
    );
  }
}

class _FilaDetalle extends StatefulWidget {
  const _FilaDetalle({
    super.key,
    required this.d,
    required this.lectura,
    required this.alCambiar,
    required this.alQuitar,
  });
  final DetalleDoc d;
  final bool lectura;
  final VoidCallback alCambiar, alQuitar;

  @override
  State<_FilaDetalle> createState() => _FilaDetalleState();
}

class _FilaDetalleState extends State<_FilaDetalle> {
  String _n(double v) =>
      v == v.truncateToDouble() ? '${v.toInt()}' : v.toString();
  late final _cant = TextEditingController(text: _n(widget.d.cantidad));
  late final _costo = TextEditingController(text: _n(widget.d.costo));
  late final _tasa = TextEditingController(text: _n(widget.d.tasa));

  @override
  void dispose() {
    _cant.dispose();
    _costo.dispose();
    _tasa.dispose();
    super.dispose();
  }

  Widget _campo(
    TextEditingController c,
    void Function(double) set, {
    int flex = 2,
  }) => Expanded(
    flex: flex,
    child: Padding(
      padding: const EdgeInsets.only(left: 4),
      child: TextField(
        controller: c,
        readOnly: widget.lectura,
        textAlign: TextAlign.right,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(isDense: true),
        onChanged: (v) {
          set(double.tryParse(v.trim()) ?? 0);
          widget.alCambiar();
        },
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final d = widget.d;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Tk.bordeSuave)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              d.codigo ?? '-',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(d.descripcion, overflow: TextOverflow.ellipsis),
          ),
          _campo(_cant, (v) => d.cantidad = v),
          _campo(_costo, (v) => d.costo = v),
          Expanded(
            flex: 2,
            child: Text(
              dineroL(d.importe),
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          _campo(_tasa, (v) => d.tasa = v),
          Expanded(
            flex: 2,
            child: Text(dineroL(d.impuesto), textAlign: TextAlign.right),
          ),
          SizedBox(
            width: 44,
            child: widget.lectura
                ? null
                : IconButton(
                    tooltip: 'Eliminar artículo',
                    icon: const FaIcon(
                      FontAwesomeIcons.trash,
                      size: 13,
                      color: Tk.peligro,
                    ),
                    onPressed: widget.alQuitar,
                  ),
          ),
        ],
      ),
    );
  }
}

/// Búsqueda de artículos (paginada) para agregarlos al documento.
class BuscarArticuloDialog extends ConsumerStatefulWidget {
  const BuscarArticuloDialog({super.key});

  @override
  ConsumerState<BuscarArticuloDialog> createState() =>
      _BuscarArticuloDialogState();
}

class _BuscarArticuloDialogState extends ConsumerState<BuscarArticuloDialog> {
  final _busqueda = TextEditingController();
  List<ArticuloItem> _items = [];
  int _pagina = 1, _paginas = 1;
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _cargar(1);
  }

  @override
  void dispose() {
    _busqueda.dispose();
    super.dispose();
  }

  Future<void> _cargar(int p) async {
    setState(() => _cargando = true);
    try {
      final r = await ref
          .read(articulosRepositoryProvider)
          .articulos(
            pagina: p,
            filtro: _busqueda.text.trim().isEmpty ? null : _busqueda.text,
          );
      if (!mounted) return;
      setState(() {
        _items = r.items;
        _pagina = r.paginaActual;
        _paginas = r.totalPaginas < 1 ? 1 : r.totalPaginas;
      });
    } on ApiException catch (e) {
      if (mounted) ref.read(avisoProvider.notifier).error(e.message);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    titulo: 'Buscar artículo',
    ancho: 760,
    onCerrar: () => Navigator.of(context).pop(),
    footer: Align(
      alignment: Alignment.centerRight,
      child: BtnSecundario(
        'Cerrar',
        onPressed: () => Navigator.of(context).pop(),
      ),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _busqueda,
                onSubmitted: (_) => _cargar(1),
                decoration: const InputDecoration(
                  isDense: true,
                  hintText: 'Código o descripción',
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _cargando ? null : () => _cargar(1),
              child: const Text('Buscar'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_cargando)
          const Text('Cargando...', style: TextStyle(color: Tk.textoSuave))
        else if (_items.isEmpty)
          const Text('No hay datos', style: TextStyle(color: Tk.textoSuave))
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 340),
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final a in _items)
                  ListTile(
                    dense: true,
                    title: Text('${a.codigo} — ${a.descripcion}'),
                    trailing: Text(dineroL(a.precio)),
                    onTap: () => Navigator.of(context).pop(a),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        PiePaginas(
          texto: 'Página $_pagina de $_paginas',
          pagina: _pagina,
          paginas: _paginas,
          cargando: _cargando,
          alCambiar: _cargar,
        ),
      ],
    ),
  );
}
