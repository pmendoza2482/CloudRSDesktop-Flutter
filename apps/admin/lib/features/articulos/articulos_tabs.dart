import 'package:cloudrs_core/auth/auth_controller.dart';
import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/dialogo.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/articulos_repository.dart';
import '../../data/catalogos_repository.dart';
import '../../data/formato.dart';
import '../../ui/catalogo/catalogo_ui.dart';
import '../inventario/inventario_fisico_page.dart';
import '../shell/permisos_admin.dart';
import '../tickets/ticket_dialog.dart';

/// Tabla simple con encabezado gris y filas alternadas (listados dentro de los modales).
class TablaSimple extends StatelessWidget {
  const TablaSimple({
    super.key,
    required this.encabezados,
    required this.filas,
    this.flex,
    this.derecha = const {},
  });
  final List<String> encabezados;
  final List<List<Widget>> filas;
  final List<int>? flex;
  final Set<int> derecha;

  Widget _celda(int i, Widget w) => Expanded(
    flex: flex?[i] ?? 1,
    child: Align(
      alignment: derecha.contains(i)
          ? Alignment.centerRight
          : Alignment.centerLeft,
      child: w,
    ),
  );

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(border: Border.all(color: Tk.bordeSuave)),
    child: Column(
      children: [
        Container(
          color: const Color(0xFFF1F3F6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              for (var i = 0; i < encabezados.length; i++)
                _celda(
                  i,
                  Text(
                    encabezados[i],
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
        ),
        for (var r = 0; r < filas.length; r++)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: r.isOdd ? Tk.filaPar : Colors.white,
              border: const Border(top: BorderSide(color: Tk.bordeSuave)),
            ),
            child: Row(
              children: [
                for (var i = 0; i < filas[r].length; i++)
                  _celda(i, filas[r][i]),
              ],
            ),
          ),
      ],
    ),
  );
}

Widget _t(String s) => Text(s, overflow: TextOverflow.ellipsis);

/// Pie "Página X de Y" con Anterior / Siguiente.
class PiePaginas extends StatelessWidget {
  const PiePaginas({
    super.key,
    required this.texto,
    required this.pagina,
    required this.paginas,
    required this.cargando,
    required this.alCambiar,
  });
  final String texto;
  final int pagina, paginas;
  final bool cargando;
  final ValueChanged<int> alCambiar;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Flexible(
        child: Text(
          texto,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13, color: Tk.textoSuave),
        ),
      ),
      const Spacer(),
      BtnSecundario(
        'Anterior',
        onPressed: pagina <= 1 || cargando ? null : () => alCambiar(pagina - 1),
      ),
      const SizedBox(width: 6),
      BtnSecundario(
        'Siguiente',
        onPressed: pagina >= paginas || cargando
            ? null
            : () => alCambiar(pagina + 1),
      ),
    ],
  );
}

// ---------------------------------------------------------------- series

/// Pestaña "Serie y garantía": series asociadas del artículo (solo lectura).
class SeriesArticuloTab extends ConsumerStatefulWidget {
  const SeriesArticuloTab({super.key, this.articuloId});
  final int? articuloId;

  @override
  ConsumerState<SeriesArticuloTab> createState() => _SeriesArticuloTabState();
}

class _SeriesArticuloTabState extends ConsumerState<SeriesArticuloTab> {
  final _busqueda = TextEditingController();
  List<SerieArticulo> _items = [];
  int _pagina = 1, _paginas = 1, _total = 0;
  bool _cargando = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    if (widget.articuloId != null) _cargar(1);
  }

  @override
  void dispose() {
    _busqueda.dispose();
    super.dispose();
  }

  Future<void> _cargar(int pagina) async {
    setState(() {
      _cargando = true;
      _error = '';
    });
    try {
      final p = await ref
          .read(articulosRepositoryProvider)
          .series(widget.articuloId!, pagina: pagina, serie: _busqueda.text);
      if (!mounted) return;
      setState(() {
        _items = p.items;
        _pagina = p.paginaActual;
        _paginas = p.totalPaginas < 1 ? 1 : p.totalPaginas;
        _total = p.total;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final existe = widget.articuloId != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Series asociadas',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            BtnSecundario(
              'Actualizar',
              onPressed: !existe || _cargando ? null : () => _cargar(1),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            SizedBox(
              width: 360,
              child: CampoTexto(
                etiqueta: 'Buscar serie',
                controller: _busqueda,
                maxLength: 100,
                hint: 'Número de serie exacto',
                soloLectura: !existe,
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: !existe || _cargando ? null : () => _cargar(1),
              child: const Text('Buscar'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_error.isNotEmpty) AlertaCat(_error),
        if (_cargando)
          const Text(
            'Cargando series...',
            style: TextStyle(color: Tk.textoSuave),
          )
        else if (!existe)
          const Text(
            'Las series se mostrarán cuando el artículo exista.',
            style: TextStyle(color: Tk.textoSuave),
          )
        else if (_items.isEmpty && _error.isEmpty)
          const Text(
            'No hay series registradas.',
            style: TextStyle(color: Tk.textoSuave),
          )
        else if (_items.isNotEmpty) ...[
          TablaSimple(
            encabezados: const [
              'Serie',
              'Situación',
              'Condición',
              'Fecha de ingreso',
            ],
            filas: [
              for (final s in _items)
                [
                  _t(s.numeroSerie),
                  _t(s.situacionTexto),
                  _t(s.condicionTexto),
                  _t(fechaHoraPlana(s.fecha)),
                ],
            ],
          ),
          const SizedBox(height: 8),
          PiePaginas(
            texto: 'Página $_pagina de $_paginas ($_total series)',
            pagina: _pagina,
            paginas: _paginas,
            cargando: _cargando,
            alCambiar: _cargar,
          ),
        ],
      ],
    );
  }
}

// ----------------------------------------------------------- movimientos

/// Pestaña "Movimientos": kardex del artículo con filtros y paginación.
class MovimientosArticuloTab extends ConsumerStatefulWidget {
  const MovimientosArticuloTab({super.key, this.articuloId});
  final int? articuloId;

  @override
  ConsumerState<MovimientosArticuloTab> createState() =>
      _MovimientosArticuloTabState();
}

class _MovimientosArticuloTabState
    extends ConsumerState<MovimientosArticuloTab> {
  final _desde = TextEditingController(), _hasta = TextEditingController();
  String _tipo = '';
  int _tamano = 50, _solicitud = 0;
  ReporteMovimientos? _r;
  bool _cargando = false;
  String _error = '';

  static const _tipos = {
    '': 'Todos',
    'Compra': 'Compra / OC',
    'Ingreso': 'Ingreso',
    'Salida': 'Salida',
    'Venta': 'Venta',
    'Devolucion': 'Devolución',
    'InventarioFisico': 'Inventario físico',
  };

  /// Venta/Devolución abre el ticket; Inventario físico abre la hoja (si tiene permiso).
  Widget _enlaceMov(MovimientoArticulo m) {
    final texto = m.tipo == 'InventarioFisico'
        ? (m.referencia ?? '')
        : (m.transaccionId?.toString() ?? '');
    VoidCallback? f;
    if (m.transaccionId != null &&
        (m.tipo == 'Venta' || m.tipo == 'Devolucion')) {
      f = () => TicketDialog.mostrarTransaccion(context, m.transaccionId!);
    } else if (m.tipo == 'InventarioFisico' &&
        (m.inventarioFisicoId ?? 0) > 0 &&
        ref
            .read(authControllerProvider)
            .tiene(PermisosAdmin.inventarioFisicoConsultar)) {
      f = () =>
          abrirModal(context, HojaInventarioDialog(id: m.inventarioFisicoId));
    }
    if (f == null) return _t(texto);
    return InkWell(
      onTap: f,
      child: Text(
        texto,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Tk.primario,
          decoration: TextDecoration.underline,
        ),
      ),
    );
  }

  bool get _hayFiltros =>
      _desde.text.isNotEmpty || _hasta.text.isNotEmpty || _tipo.isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (widget.articuloId != null) _cargar(1);
  }

  @override
  void dispose() {
    _desde.dispose();
    _hasta.dispose();
    super.dispose();
  }

  Future<void> _cargar(int pagina) async {
    final id = ++_solicitud;
    setState(() {
      _cargando = true;
      _error = '';
    });
    try {
      final r = await ref
          .read(articulosRepositoryProvider)
          .movimientos(
            widget.articuloId!,
            pagina: pagina,
            tamano: _tamano,
            desde: _desde.text.trim(),
            hasta: _hasta.text.trim(),
            tipo: _tipo,
          );
      if (!mounted || id != _solicitud) return;
      setState(() => _r = r);
    } on ApiException catch (e) {
      if (!mounted || id != _solicitud) return;
      setState(() {
        _r = null;
        _error = e.message;
      });
    } finally {
      if (mounted && id == _solicitud) setState(() => _cargando = false);
    }
  }

  void _aplicar() {
    final d = _desde.text.trim(), h = _hasta.text.trim();
    if (d.isNotEmpty && h.isNotEmpty && d.compareTo(h) > 0) {
      ref
          .read(avisoProvider.notifier)
          .error('La fecha desde no puede ser mayor que la fecha hasta.');
      return;
    }
    _cargar(1);
  }

  String _cant(double n) => '${n >= 0 ? '+' : '−'}${numeroFmt(n.abs())}';

  @override
  Widget build(BuildContext context) {
    if (widget.articuloId == null) {
      return const Text(
        'Guarde el artículo antes de consultar sus movimientos.',
        style: TextStyle(color: Tk.textoSuave),
      );
    }
    final r = _r;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            SizedBox(
              width: 170,
              child: CampoFecha(etiqueta: 'Fecha desde', controller: _desde),
            ),
            SizedBox(
              width: 170,
              child: CampoFecha(etiqueta: 'Fecha hasta', controller: _hasta),
            ),
            SizedBox(
              width: 180,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const EtiquetaCampo('Tipo'),
                  DropdownButtonFormField<String>(
                    initialValue: _tipo,
                    isExpanded: true,
                    decoration: const InputDecoration(isDense: true),
                    items: [
                      for (final e in _tipos.entries)
                        DropdownMenuItem(value: e.key, child: Text(e.value)),
                    ],
                    onChanged: _cargando
                        ? null
                        : (v) => setState(() => _tipo = v ?? ''),
                  ),
                ],
              ),
            ),
            FilledButton(
              onPressed: _cargando ? null : _aplicar,
              child: const Text('Aplicar'),
            ),
            BtnSecundario(
              'Limpiar',
              onPressed: _cargando || !_hayFiltros
                  ? null
                  : () {
                      _desde.clear();
                      _hasta.clear();
                      setState(() => _tipo = '');
                      _cargar(1);
                    },
            ),
            SizedBox(
              width: 110,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const EtiquetaCampo('Por página'),
                  DropdownButtonFormField<int>(
                    initialValue: _tamano,
                    decoration: const InputDecoration(isDense: true),
                    items: [
                      for (final s in const [25, 50, 100, 200])
                        DropdownMenuItem(value: s, child: Text('$s')),
                    ],
                    onChanged: (v) {
                      _tamano = v ?? 50;
                      _cargar(1);
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_error.isNotEmpty) AlertaCat(_error, accion: () => _cargar(1)),
        if (_cargando)
          const Text(
            'Cargando movimientos...',
            style: TextStyle(color: Tk.textoSuave),
          ),
        if (r != null) ...[
          Row(
            children: [
              _total('Entradas', numeroFmt(r.totalEntradas), Tk.verde),
              const SizedBox(width: 10),
              _total('Salidas', numeroFmt(r.totalSalidas), Tk.peligro),
              const SizedBox(width: 10),
              _total(
                'Movimiento neto',
                _cant(r.neto),
                r.neto >= 0 ? Tk.verde : Tk.peligro,
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (r.items.isEmpty)
            Text(
              _hayFiltros
                  ? 'No hay movimientos para los filtros aplicados.'
                  : 'El artículo no tiene movimientos registrados.',
              style: const TextStyle(color: Tk.textoSuave),
            )
          else ...[
            TablaSimple(
              encabezados: const [
                'Tipo',
                'Cantidad',
                'Fecha',
                'OC #',
                'Transacción',
              ],
              derecha: const {1},
              filas: [
                for (final m in r.items)
                  [
                    _t(m.tipoTexto),
                    Text(
                      _cant(m.cantidad),
                      style: TextStyle(
                        color: m.cantidad >= 0 ? Tk.verde : Tk.peligro,
                      ),
                    ),
                    _t(m.fecha == null ? 'Sin fecha' : fechaHoraPlana(m.fecha)),
                    _t(m.tipo == 'Compra' ? (m.ocNumero ?? '') : ''),
                    _enlaceMov(m),
                  ],
              ],
            ),
            const SizedBox(height: 8),
            PiePaginas(
              texto:
                  'Página ${r.currentPage} de ${r.totalPages < 1 ? 1 : r.totalPages} · ${r.totalItems} movimientos',
              pagina: r.currentPage,
              paginas: r.totalPages,
              cargando: _cargando,
              alCambiar: _cargar,
            ),
          ],
        ],
      ],
    );
  }

  Widget _total(String t, String v, Color c) => Expanded(
    child: Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        border: Border.all(color: Tk.bordeSuave),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        children: [
          Text(t, style: const TextStyle(fontSize: 12, color: Tk.textoSuave)),
          Text(
            v,
            style: TextStyle(fontWeight: FontWeight.w700, color: c),
          ),
        ],
      ),
    ),
  );
}

// ----------------------------------------------------------- proveedores

/// Selector de proveedor (combo de proveedores con búsqueda). Devuelve la opción elegida.
Future<OpcionCombo?> seleccionarProveedor(BuildContext context) =>
    showDialog<OpcionCombo>(
      context: context,
      builder: (_) => const _SelectorProveedor(),
    );

class _SelectorProveedor extends ConsumerStatefulWidget {
  const _SelectorProveedor();

  @override
  ConsumerState<_SelectorProveedor> createState() => _SelectorProveedorState();
}

class _SelectorProveedorState extends ConsumerState<_SelectorProveedor> {
  final _busqueda = TextEditingController();
  List<OpcionCombo>? _todos;

  @override
  void initState() {
    super.initState();
    ref
        .read(articulosRepositoryProvider)
        .proveedoresCombo()
        .then((l) => mounted ? setState(() => _todos = l) : null);
  }

  @override
  void dispose() {
    _busqueda.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = _busqueda.text.trim().toLowerCase();
    final lista = (_todos ?? const <OpcionCombo>[])
        .where(
          (p) =>
              t.isEmpty || p.texto.toLowerCase().contains(t) || '${p.id}' == t,
        )
        .toList();
    return AppDialog(
      titulo: 'Seleccionar proveedor',
      ancho: 640,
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
          TextField(
            controller: _busqueda,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              isDense: true,
              hintText: 'Buscar por nombre o ID',
            ),
          ),
          const SizedBox(height: 10),
          if (_todos == null)
            const Text('Cargando...', style: TextStyle(color: Tk.textoSuave))
          else if (lista.isEmpty)
            const Text(
              'No hay proveedores.',
              style: TextStyle(color: Tk.textoSuave),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 360),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final p in lista)
                    ListTile(
                      dense: true,
                      title: Text(p.texto),
                      leading: Text('${p.id}'),
                      trailing: const Text(
                        'Seleccionar',
                        style: TextStyle(color: Tk.primario),
                      ),
                      onTap: () => Navigator.of(context).pop(p),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Pestaña "Proveedores" de un artículo existente: proveedores asociados y alta de relación.
class ProveedoresArticuloTab extends ConsumerStatefulWidget {
  const ProveedoresArticuloTab({super.key, required this.articuloId});
  final int articuloId;

  @override
  ConsumerState<ProveedoresArticuloTab> createState() =>
      _ProveedoresArticuloTabState();
}

class _ProveedoresArticuloTabState
    extends ConsumerState<ProveedoresArticuloTab> {
  List<ProveedorDeArticulo> _items = [];
  bool _cargando = false, _guardando = false;
  String _error = '';
  OpcionCombo? _nuevo;
  final _costo = TextEditingController(), _ref = TextEditingController();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _costo.dispose();
    _ref.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = '';
    });
    try {
      final l = await ref
          .read(articulosRepositoryProvider)
          .proveedoresDe(widget.articuloId);
      if (mounted) setState(() => _items = l);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _error = e.message);
        ref.read(avisoProvider.notifier).error(e.message);
      }
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _elegir() async {
    final p = await seleccionarProveedor(context);
    if (p == null || !mounted) return;
    setState(() {
      _nuevo = p;
      _costo.clear();
      _ref.clear();
    });
  }

  Future<void> _guardar() async {
    final aviso = ref.read(avisoProvider.notifier);
    final costo = double.tryParse(_costo.text.trim().replaceAll(',', ''));
    if (costo == null) {
      aviso.error('Costo es requerido.');
      return;
    }
    setState(() => _guardando = true);
    try {
      final msg = await ref
          .read(articulosRepositoryProvider)
          .asociarProveedor(
            articuloId: widget.articuloId,
            proveedorId: _nuevo!.id,
            costo: costo,
            referencia: _ref.text.trim(),
          );
      aviso.exito(msg);
      if (!mounted) return;
      setState(() => _nuevo = null);
      await _cargar();
    } on ApiException catch (e) {
      aviso.error(e.message);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          const Expanded(
            child: Text(
              'Proveedores del artículo',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          FilledButton(
            onPressed: _cargando || _guardando ? null : _elegir,
            child: const Text('Agregar proveedor'),
          ),
        ],
      ),
      const SizedBox(height: 10),
      if (_nuevo != null)
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            border: Border.all(color: Tk.bordeSuave),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Proveedor: ${_nuevo!.texto}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: CampoTexto(
                      etiqueta: 'Costo',
                      controller: _costo,
                      requerido: true,
                      numerico: true,
                      decimal: true,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: CampoTexto(etiqueta: 'Referencia', controller: _ref),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: _guardando ? null : _guardar,
                    child: Text(_guardando ? 'Guardando...' : 'Guardar'),
                  ),
                  const SizedBox(width: 6),
                  BtnSecundario(
                    'Cancelar',
                    onPressed: _guardando
                        ? null
                        : () => setState(() => _nuevo = null),
                  ),
                ],
              ),
            ],
          ),
        ),
      if (_error.isNotEmpty) AlertaCat(_error, accion: _cargar),
      if (_cargando)
        const Text(
          'Cargando proveedores...',
          style: TextStyle(color: Tk.textoSuave),
        )
      else if (_items.isEmpty && _error.isEmpty)
        const Text(
          'El artículo no tiene proveedores asociados.',
          style: TextStyle(color: Tk.textoSuave),
        )
      else if (_items.isNotEmpty)
        TablaSimple(
          encabezados: const ['Proveedor', 'Referencia', 'Impuesto', 'Costo'],
          flex: const [3, 2, 1, 1],
          derecha: const {2, 3},
          filas: [
            for (final p in _items)
              [
                _t(p.proveedor),
                _t(p.referencia),
                _t(p.impuesto == null ? '—' : numeroFmt(p.impuesto)),
                _t(p.costo == null ? '—' : dineroL(p.costo)),
              ],
          ],
        ),
    ],
  );
}

// -------------------------------------------------------------- mensajes

/// Selector de mensaje de artículo (paginado, con búsqueda). Devuelve el mensaje elegido.
Future<ArticuloMensaje?> seleccionarMensaje(BuildContext context) =>
    showDialog<ArticuloMensaje>(
      context: context,
      builder: (_) => const _SelectorMensaje(),
    );

class _SelectorMensaje extends ConsumerStatefulWidget {
  const _SelectorMensaje();

  @override
  ConsumerState<_SelectorMensaje> createState() => _SelectorMensajeState();
}

class _SelectorMensajeState extends ConsumerState<_SelectorMensaje> {
  final _busqueda = TextEditingController();
  List<ArticuloMensaje> _items = [];
  int _pagina = 1, _paginas = 1;
  bool _cargando = true;
  String _error = '';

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

  Future<void> _cargar(int pagina) async {
    setState(() {
      _cargando = true;
      _error = '';
    });
    try {
      final p = await ref
          .read(catalogosRepositoryProvider)
          .mensajes(
            pagina: pagina,
            filtro: _busqueda.text.trim().isEmpty ? null : _busqueda.text,
          );
      if (!mounted) return;
      setState(() {
        _items = p.items;
        _pagina = p.paginaActual;
        _paginas = p.totalPaginas < 1 ? 1 : p.totalPaginas;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    titulo: 'Seleccionar mensaje de artículo',
    ancho: 700,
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
                  hintText: 'Buscar por título o mensaje',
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
        if (_error.isNotEmpty)
          AlertaCat(_error, accion: () => _cargar(_pagina)),
        if (_cargando)
          const Text('Cargando...', style: TextStyle(color: Tk.textoSuave))
        else if (_items.isEmpty && _error.isEmpty)
          const Text('No hay mensajes.', style: TextStyle(color: Tk.textoSuave))
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 330),
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final m in _items)
                  ListTile(
                    dense: true,
                    leading: Text('${m.id}'),
                    title: Text(m.titulo),
                    subtitle: Text(
                      m.mensaje,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Text(
                      'Seleccionar',
                      style: TextStyle(color: Tk.primario),
                    ),
                    onTap: () => Navigator.of(context).pop(m),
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
