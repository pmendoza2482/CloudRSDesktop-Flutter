import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../../data/formato.dart';
import '../../ui/admin_ui.dart';
import 'exportador.dart';
import 'reporte_modelo.dart';

class TarjetaRep {
  const TarjetaRep(this.etiqueta, this.key, this.tipo);
  final String etiqueta, key;
  final TipoCol tipo;
}

/// Definición de un reporte con panel de parámetros (compras, ventas, resumidas, mejores clientes).
class ConfigReporte {
  const ConfigReporte({
    required this.titulo,
    required this.subtitulo,
    required this.nombreArchivo,
    required this.columnas,
    required this.defs,
    required this.consultar,
    this.cargarOpciones,
    this.opsFecha = const ['>=', '=', '<='],
    this.permiteOr = true,
    this.validar,
    this.sortInicial,
    this.descInicial = false,
    this.tamano = 10,
    this.tamanos,
    this.tamanoExportar = 500,
    this.exportaTodo = true,
    this.tarjetas = const [],
    this.totales,
    this.clavesTotal = const {},
  });

  final String titulo, subtitulo, nombreArchivo;
  final List<ColRep> columnas;
  final List<DefParam> defs;
  final Future<ReporteTabla> Function(WidgetRef ref, ConsultaRep q) consultar;

  /// Opciones de los parámetros de tipo combo (clave = `DefParam.key`).
  final Future<Map<String, List<OpcionRep>>> Function(WidgetRef ref)?
  cargarOpciones;
  final List<String> opsFecha;
  final bool permiteOr;
  final String? Function(List<ParamActivo> params)? validar;
  final String? sortInicial;
  final bool descInicial;
  final int tamano;
  final List<int>? tamanos;
  final int tamanoExportar;

  /// `false` = exporta solo la página visible (como la web en Mejores clientes).
  final bool exportaTodo;
  final List<TarjetaRep> tarjetas;

  /// Totales del conjunto completo; por omisión los del backend.
  final Map<String, dynamic>? Function(ReporteTabla t)? totales;

  /// Columnas que muestran total en el pie de la tabla y en la exportación.
  final Set<String> clavesTotal;
}

class ReportePagina extends ConsumerStatefulWidget {
  const ReportePagina({super.key, required this.config});
  final ConfigReporte config;

  @override
  ConsumerState<ReportePagina> createState() => _ReportePaginaState();
}

class _ReportePaginaState extends ConsumerState<ReportePagina> {
  ConfigReporte get c => widget.config;
  final List<ParamActivo> _params = [];
  int _sigId = 1;
  String _agregar = '';
  ReporteTabla? _tabla;
  int _pagina = 1;
  late int _tamano = c.tamano;
  late String? _sortField = c.sortInicial;
  late bool _desc = c.descInicial;
  bool _cargando = false, _exportando = false;
  String _error = '', _errorFiltro = '';
  int _solicitud = 0;
  Map<String, List<OpcionRep>> _opciones = {};

  @override
  void initState() {
    super.initState();
    final carga = c.cargarOpciones;
    if (carga != null) {
      carga(ref).then((o) {
        if (mounted) setState(() => _opciones = o);
      }, onError: (_) {});
    }
  }

  List<OpcionRep> _opcionesDe(DefParam d) =>
      d.opciones ?? _opciones[d.key] ?? const [];

  // ---- parámetros
  List<DefParam> get _agregables => [
    for (final d in c.defs)
      if (d.tipo == TipoParam.fecha
          ? _params.where((p) => p.def.key == d.key).length < 2
          : !_params.any((p) => p.def.key == d.key))
        d,
  ];

  void _anadir() {
    final d = c.defs.where((x) => x.key == _agregar).firstOrNull;
    if (d == null) return;
    setState(() {
      _params.add(
        ParamActivo(
          _sigId++,
          d,
          join: 'AND',
          op: c.opsFecha.first,
          valor: d.valorInicial,
        ),
      );
      _agregar = '';
    });
  }

  void _limpiar() => setState(() {
    _params.clear();
    _errorFiltro = '';
    _pagina = 1;
    _tabla = null;
    _error = '';
  });

  ConsultaRep _consulta(int pagina, int tamano) => ConsultaRep(
    params: List.of(_params),
    pagina: pagina,
    tamano: tamano,
    sortField: _sortField,
    desc: _desc,
  );

  Future<void> _generar() async {
    final e = c.validar?.call(_params) ?? '';
    setState(() => _errorFiltro = e);
    if (e.isNotEmpty) return;
    _pagina = 1;
    await _cargar();
  }

  Future<void> _cargar() async {
    if (_cargando) return;
    final id = ++_solicitud;
    setState(() {
      _cargando = true;
      _error = '';
    });
    try {
      final t = await c.consultar(ref, _consulta(_pagina, _tamano));
      if (!mounted || id != _solicitud) return;
      setState(() {
        _tabla = t;
        _pagina = t.paginaActual < 1 ? 1 : t.paginaActual;
      });
    } on ApiException catch (e) {
      if (!mounted || id != _solicitud) return;
      setState(() {
        _tabla = null;
        _error = e.message;
      });
    } finally {
      if (mounted && id == _solicitud) setState(() => _cargando = false);
    }
  }

  void _ordenar(ColRep col) {
    final k = col.sortKey;
    if (k == null || _cargando) return;
    setState(() {
      if (_sortField == k) {
        _desc = !_desc;
      } else {
        _sortField = k;
        _desc = false;
      }
      _pagina = 1;
    });
    _cargar();
  }

  Map<String, dynamic>? get _totales {
    final t = _tabla;
    if (t == null) return null;
    return c.totales != null ? c.totales!(t) : t.totales;
  }

  // ---- exportación
  Future<DocReporte?> _documento() async {
    final t = _tabla;
    if (t == null || t.filas.isEmpty) return null;
    var filas = t.filas;
    var tot = _totales;
    if (c.exportaTodo && t.totalPaginas > 1) {
      filas = [];
      for (var p = 1; p <= t.totalPaginas; p++) {
        final r = await c.consultar(ref, _consulta(p, c.tamanoExportar));
        filas.addAll(r.filas);
        tot ??= r.totales;
      }
    }
    final totalExport = tot == null || c.clavesTotal.isEmpty
        ? null
        : {
            for (final k in c.clavesTotal)
              if (tot.containsKey(k)) k: tot[k],
          };
    return DocReporte(
      titulo: c.titulo,
      columnas: c.columnas,
      filas: filas,
      filtros: _textoFiltros(),
      totales: totalExport,
      nombreArchivo: c.nombreArchivo,
    );
  }

  String _textoFiltros() => textoFiltros(
    _params,
    conJoin: c.permiteOr,
    valorVisible: (p) {
      if (p.def.tipo != TipoParam.combo) return p.valor.trim();
      final o = _opcionesDe(p.def).where((x) => x.valor == p.valor).firstOrNull;
      return o?.texto ?? p.valor;
    },
  );

  Future<void> _exportar(
    Future<Object?> Function(DocReporte d) accion, {
    String? exito,
  }) async {
    if (_exportando) return;
    final aviso = ref.read(avisoProvider.notifier);
    setState(() => _exportando = true);
    try {
      final d = await _documento();
      if (d == null) return;
      final r = await accion(d);
      if (exito != null && r is String) aviso.exito('$exito\n$r');
    } on ApiException catch (e) {
      aviso.error(e.message);
    } catch (e) {
      aviso.error('No fue posible generar el documento: $e');
    } finally {
      if (mounted) setState(() => _exportando = false);
    }
  }

  // ---- UI
  @override
  Widget build(BuildContext context) {
    final puede =
        !_cargando &&
        !_exportando &&
        _tabla != null &&
        _tabla!.filas.isNotEmpty;
    Widget accion(FaIconData i, String t, VoidCallback? f) => TextButton.icon(
      onPressed: f,
      icon: FaIcon(i, size: 13, color: f == null ? Tk.textoSuave : Tk.primario),
      label: Text(t, style: const TextStyle(fontSize: 13, color: Tk.texto)),
    );
    return VeloCarga(
      cargando: _cargando || _exportando,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.titulo,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 17,
                        ),
                      ),
                      Text(
                        c.subtitulo,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Tk.textoSuave,
                        ),
                      ),
                    ],
                  ),
                ),
                accion(
                  FontAwesomeIcons.print,
                  'Imprimir',
                  puede
                      ? () => _exportar((d) async {
                          await imprimirReporte(d);
                          return null;
                        })
                      : null,
                ),
                accion(
                  FontAwesomeIcons.fileExcel,
                  'Abrir en Excel',
                  puede
                      ? () => _exportar(
                          abrirEnExcel,
                          exito: 'Excel guardado en Descargas:',
                        )
                      : null,
                ),
                accion(
                  FontAwesomeIcons.filePdf,
                  'Abrir en PDF',
                  puede ? () => _exportar(abrirEnPdf) : null,
                ),
              ],
            ),
            const Divider(height: 14, color: Tk.bordeSuave),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 290, child: _panel()),
                  const SizedBox(width: 12),
                  Expanded(child: _cuerpo()),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _panel() {
    final agregables = _agregables;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: Tk.bordeSuave),
        borderRadius: BorderRadius.circular(6),
        color: Colors.white,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Parámetros',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            const Text(
              'Selecciona un parámetro, pulsa Añadir, completa el valor y luego Generar.',
              style: TextStyle(fontSize: 12, color: Tk.textoSuave),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('add-${_params.length}'),
                    initialValue: _agregar.isEmpty ? '' : _agregar,
                    isExpanded: true,
                    decoration: const InputDecoration(isDense: true),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('-- Seleccionar --'),
                      ),
                      for (final d in agregables)
                        DropdownMenuItem(value: d.key, child: Text(d.etiqueta)),
                    ],
                    onChanged: (v) => setState(() => _agregar = v ?? ''),
                  ),
                ),
                const SizedBox(width: 6),
                OutlinedButton(
                  onPressed: _agregar.isEmpty ? null : _anadir,
                  child: const Text('Añadir'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < _params.length; i++) _paramW(i),
            if (_errorFiltro.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  _errorFiltro,
                  style: const TextStyle(fontSize: 12.5, color: Tk.peligro),
                ),
              ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _cargando ? null : _generar,
                child: const Text('Generar'),
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _cargando ? null : _limpiar,
                child: const Text('Limpiar'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _paramW(int i) {
    final p = _params[i];
    final d = p.def;
    Widget campo;
    switch (d.tipo) {
      case TipoParam.texto:
        campo = TextFormField(
          key: ValueKey('p${p.id}'),
          initialValue: p.valor,
          decoration: const InputDecoration(
            isDense: true,
            hintText: 'Ingresar valor',
          ),
          onChanged: (v) => p.valor = v,
        );
      case TipoParam.combo:
        final ops = _opcionesDe(d);
        campo = DropdownButtonFormField<String>(
          key: ValueKey('p${p.id}-${ops.length}'),
          initialValue: ops.any((o) => o.valor == p.valor) ? p.valor : '',
          isExpanded: true,
          decoration: const InputDecoration(isDense: true),
          items: [
            if (d.valorInicial.isEmpty)
              const DropdownMenuItem(
                value: '',
                child: Text('-- Seleccionar --'),
              ),
            for (final o in ops)
              DropdownMenuItem(
                value: o.valor,
                child: Text(o.texto, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) => setState(() => p.valor = v ?? ''),
        );
      case TipoParam.fecha:
        campo = Row(
          children: [
            SizedBox(
              width: 76,
              child: DropdownButtonFormField<String>(
                key: ValueKey('o${p.id}'),
                initialValue: p.op,
                decoration: const InputDecoration(isDense: true),
                items: [
                  for (final o in c.opsFecha)
                    DropdownMenuItem(value: o, child: Text(o)),
                ],
                onChanged: (v) => setState(() => p.op = v ?? p.op),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: OutlinedButton(
                onPressed: () async {
                  final act = DateTime.tryParse(p.valor);
                  final f = await showDatePicker(
                    context: context,
                    initialDate: act ?? DateTime.now(),
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2200),
                  );
                  if (f != null) setState(() => p.valor = ymd(f));
                },
                child: Text(p.valor.isEmpty ? 'aaaa-mm-dd' : p.valor),
              ),
            ),
          ],
        );
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        border: Border.all(color: Tk.bordeSuave),
        borderRadius: BorderRadius.circular(6),
        color: const Color(0xFFF8FAFC),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (i > 0 && c.permiteOr)
                SizedBox(
                  width: 70,
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('j${p.id}'),
                    initialValue: p.join,
                    decoration: const InputDecoration(isDense: true),
                    items: const [
                      DropdownMenuItem(value: 'AND', child: Text('And')),
                      DropdownMenuItem(value: 'OR', child: Text('Or')),
                    ],
                    onChanged: (v) => p.join = v ?? 'AND',
                  ),
                ),
              if (i > 0 && c.permiteOr) const SizedBox(width: 6),
              Expanded(
                child: Text(
                  d.etiqueta,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                tooltip: 'Quitar',
                visualDensity: VisualDensity.compact,
                icon: const FaIcon(FontAwesomeIcons.xmark, size: 13),
                onPressed: () => setState(() => _params.removeAt(i)),
              ),
            ],
          ),
          campo,
        ],
      ),
    );
  }

  Widget _cuerpo() {
    final t = _tabla;
    final tot = _totales;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_error.isNotEmpty)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFF8D7DA),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _error,
                    style: const TextStyle(color: Color(0xFF842029)),
                  ),
                ),
                TextButton(
                  onPressed: _cargando ? null : _cargar,
                  child: const Text('Reintentar'),
                ),
              ],
            ),
          ),
        if (tot != null && c.tarjetas.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                for (final k in c.tarjetas)
                  _tarjeta(
                    k.etiqueta,
                    formatearCelda(
                      ColRep(k.key, k.etiqueta, tipo: k.tipo),
                      tot[k.key],
                    ),
                  ),
              ],
            ),
          ),
        Expanded(child: _tablaW(t, tot)),
        const SizedBox(height: 8),
        _pie(t),
      ],
    );
  }

  Widget _tarjeta(String et, String v) => Container(
    width: 170,
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      border: Border.all(color: Tk.bordeSuave),
      borderRadius: BorderRadius.circular(6),
      color: Colors.white,
    ),
    child: Column(
      children: [
        Text(et, style: const TextStyle(fontSize: 12, color: Tk.textoSuave)),
        Text(
          v.isEmpty ? '—' : v,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );

  double _ancho(ColRep col) => col.derecha
      ? 120
      : switch (col.tipo) {
          TipoCol.fechaHora || TipoCol.fechaSola => 140,
          _ =>
            col.key.contains('escripcion') || col.key == 'cliente' ? 220 : 150,
        };

  Widget _tablaW(ReporteTabla? t, Map<String, dynamic>? tot) {
    final cols = c.columnas;
    final total = cols.fold<double>(0, (s, x) => s + _ancho(x)) + 24;
    final filaTot = tot == null || c.clavesTotal.isEmpty
        ? null
        : DocReporte(
            titulo: '',
            columnas: cols,
            filas: const [],
            totales: {
              for (final k in c.clavesTotal)
                if (tot.containsKey(k)) k: tot[k],
            },
          ).filaTotalesTexto();

    Widget celda(ColRep x, String s, {bool negrita = false, Color? color}) =>
        SizedBox(
          width: _ancho(x),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              s,
              overflow: TextOverflow.ellipsis,
              textAlign: x.derecha ? TextAlign.right : TextAlign.left,
              style: TextStyle(
                fontSize: 13,
                fontWeight: negrita ? FontWeight.w700 : null,
                color: color,
              ),
            ),
          ),
        );

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: Tk.bordeSuave),
        color: Colors.white,
      ),
      child: LayoutBuilder(
        builder: (ctx, bc) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: total < bc.maxWidth ? bc.maxWidth : total,
            child: Column(
              children: [
                Container(
                  color: const Color(0xFFF1F3F6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      for (final x in cols)
                        SizedBox(
                          width: _ancho(x),
                          child: InkWell(
                            onTap: x.sortKey == null ? null : () => _ordenar(x),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              child: Row(
                                mainAxisAlignment: x.derecha
                                    ? MainAxisAlignment.end
                                    : MainAxisAlignment.start,
                                children: [
                                  Flexible(
                                    child: Text(
                                      x.label,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  if (x.sortKey != null) ...[
                                    const SizedBox(width: 3),
                                    Icon(
                                      _sortField != x.sortKey
                                          ? Icons.unfold_more
                                          : (_desc
                                                ? Icons.arrow_downward
                                                : Icons.arrow_upward),
                                      size: 13,
                                      color: Tk.textoSuave,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: t == null || t.filas.isEmpty
                      ? Center(
                          child: Text(
                            t == null
                                ? (_cargando
                                      ? ''
                                      : 'Indica los parámetros y pulsa Generar.')
                                : 'No hay datos',
                            style: const TextStyle(color: Tk.textoSuave),
                          ),
                        )
                      : ListView.builder(
                          itemCount: t.filas.length,
                          itemBuilder: (_, i) {
                            final f = t.filas[i];
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              color: i.isOdd ? Tk.filaPar : Colors.white,
                              child: Row(
                                children: [
                                  for (final x in cols)
                                    celda(x, formatearCelda(x, f[x.key])),
                                ],
                              ),
                            );
                          },
                        ),
                ),
                if (filaTot != null && t != null && t.filas.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: const BoxDecoration(
                      color: Color(0xFFF1F3F6),
                      border: Border(top: BorderSide(color: Tk.bordeSuave)),
                    ),
                    child: Row(
                      children: [
                        for (var i = 0; i < cols.length; i++)
                          celda(cols[i], filaTot[i], negrita: true),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pie(ReporteTabla? t) {
    final paginas = (t?.totalPaginas ?? 1) < 1 ? 1 : (t?.totalPaginas ?? 1);
    return Row(
      children: [
        Text('Página $_pagina de $paginas'),
        const SizedBox(width: 8),
        Text(
          '(Total: ${t?.totalItems ?? 0})',
          style: const TextStyle(color: Tk.textoSuave),
        ),
        const Spacer(),
        if (c.tamanos != null) ...[
          const Text(
            'Por página',
            style: TextStyle(fontSize: 12.5, color: Tk.textoSuave),
          ),
          const SizedBox(width: 6),
          DropdownButton<int>(
            value: _tamano,
            isDense: true,
            items: [
              for (final s in c.tamanos!)
                DropdownMenuItem(value: s, child: Text('$s')),
            ],
            onChanged: _cargando
                ? null
                : (v) {
                    setState(() {
                      _tamano = v ?? _tamano;
                      _pagina = 1;
                    });
                    _cargar();
                  },
          ),
          const SizedBox(width: 12),
        ],
        OutlinedButton(
          onPressed: _pagina <= 1 || _cargando
              ? null
              : () {
                  _pagina--;
                  _cargar();
                },
          child: const Text('Anterior'),
        ),
        const SizedBox(width: 6),
        OutlinedButton(
          onPressed: _pagina >= paginas || _cargando
              ? null
              : () {
                  _pagina++;
                  _cargar();
                },
          child: const Text('Siguiente'),
        ),
      ],
    );
  }
}

/// Util de totales para el cliente: suma de una columna sobre las filas.
double sumaCol(List<Map<String, dynamic>> filas, String key) =>
    filas.fold(0.0, (s, f) => s + (numeroDe(f[key]) ?? 0));

String dineroOVacio(num? v) => v == null ? '—' : dineroL(v);
