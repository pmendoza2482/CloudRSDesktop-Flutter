import 'dart:async';

import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/dialogo.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../../data/api_base.dart' show entero;
import '../../data/articulos_repository.dart';
import '../../data/avisos_repository.dart';
import '../../data/compras_repository.dart';
import '../../data/formato.dart';
import '../../ui/catalogo/catalogo_ui.dart';
import '../articulos/articulos_page.dart';
import '../articulos/articulos_tabs.dart' show PiePaginas;
import '../compras/documentos_page.dart';
import '../compras/recepcion_dialog.dart';
import '../dashboard/avisos_state.dart';

/// Categorías del panel (`CategoriaAviso`).
enum CategoriaAviso {
  reposicion('Reposición', 'reposicion'),
  compras('Compras pendientes de recibir', 'compras-pendientes'),
  cotizaciones('Cotizaciones próximas a vencer', 'cotizaciones-por-vencer'),
  pedidosWeb('Pedidos web nuevos', 'pedidos-web-nuevos'),
  pedidosWebPorVencer('Pedidos web por vencer', 'pedidos-web-por-vencer');

  const CategoriaAviso(this.titulo, this.ruta);
  final String titulo, ruta;
}

class _Col {
  const _Col(this.titulo, this.flex, this.texto, {this.derecha = false});
  final String titulo;
  final int flex;
  final String Function(Map<String, dynamic>) texto;
  final bool derecha;
}

String _s(Object? v) => (v ?? '').toString();

String _num(Object? v) => v is num ? numeroFmt(v) : '—';

String _fechaLocal(Object? v) =>
    fechaHoraPlana(v is String ? DateTime.tryParse(v) : null);

List<_Col> _columnas(CategoriaAviso c) => switch (c) {
  CategoriaAviso.reposicion => [
    _Col(
      'Artículo',
      4,
      (m) =>
          '${_s(m['codigo'])}\n${_s(m['descripcion'])}\nUnidad: ${_s(m['unidadDeMedida']).isEmpty ? '—' : _s(m['unidadDeMedida'])}',
    ),
    _Col(
      'Posición de inventario',
      2,
      (m) =>
          '${_num(m['posicionInventario'])}${(m['posicionInventario'] is num && (m['posicionInventario'] as num) < 0) ? '\nSaldo negativo' : ''}',
      derecha: true,
    ),
    _Col('Punto de reorden', 2, (m) => _num(m['puntoReorden']), derecha: true),
    _Col('Nivel objetivo', 2, (m) => _num(m['nivelReposicion']), derecha: true),
    _Col(
      'Reposición',
      3,
      (m) => m['configuracionValida'] == true
          ? 'Sugerida: ${_num(m['cantidadSugerida'])} ${_s(m['unidadDeMedida'])}'
          : 'Revisar nivel de reposición\nNo calculada',
    ),
  ],
  CategoriaAviso.compras => [
    _Col('Compra', 2, (m) => _s(m['numero'])),
    _Col(
      'Proveedor',
      3,
      (m) => _s(m['proveedor']).isEmpty ? '—' : _s(m['proveedor']),
    ),
    _Col('Creada', 2, (m) => _fechaLocal(m['fechaCreacion'])),
    _Col('Días', 1, (m) => _s(m['diasPendiente']), derecha: true),
    _Col('Estado', 2, (m) => _s(m['estadoRecepcion'])),
    _Col('Líneas', 1, (m) => _s(m['lineasPendientes']), derecha: true),
  ],
  CategoriaAviso.cotizaciones => [
    _Col('Cotización', 2, (m) => _s(m['numero'])),
    _Col(
      'Cliente',
      4,
      (m) =>
          '${_s(m['nombreCliente'])}${_s(m['contacto']).isEmpty ? '' : '\n${_s(m['contacto'])}'}',
    ),
    _Col('Fecha', 2, (m) => fechaHoraHn(m['fechaUtc'])),
    _Col('Vence', 2, (m) => fechaHoraHn(m['venceUtc'])),
    _Col(
      'Total',
      2,
      (m) => '${_s(m['moneda'])} ${_num(m['total'])}'.trim(),
      derecha: true,
    ),
  ],
  CategoriaAviso.pedidosWeb => [
    _Col(
      'Pedido',
      2,
      (m) => _s(m['numeroOrden']).isEmpty ? '—' : _s(m['numeroOrden']),
    ),
    _Col('Cliente', 4, (m) => _s(m['nombreCliente'])),
    _Col('Creado', 2, (m) => _fechaLocal(m['fechaCreacion'])),
    _Col('Total', 2, (m) => dineroL(m['total'] as num?), derecha: true),
  ],
  CategoriaAviso.pedidosWebPorVencer => [
    _Col(
      'Pedido',
      2,
      (m) => _s(m['numeroOrden']).isEmpty ? '—' : _s(m['numeroOrden']),
    ),
    _Col('Cliente', 4, (m) => _s(m['nombreCliente'])),
    _Col('Creado', 2, (m) => _fechaLocal(m['fechaCreacion'])),
    _Col('Vence', 2, (m) => _fechaLocal(m['fechaExpiracion'])),
    _Col('Total', 2, (m) => dineroL(m['total'] as num?), derecha: true),
  ],
};

/// Panel de Notificaciones (`NotificacionesPanelComponent`): una pestaña por categoría de aviso.
/// Los avisos se calculan al consultar: no hay leído/no leído ni historial.
/// Las cotizaciones y pedidos web se atienden en el POS, por eso aquí solo se consultan.
class NotificacionesPanel extends ConsumerStatefulWidget {
  const NotificacionesPanel({
    super.key,
    this.inicial = CategoriaAviso.reposicion,
  });
  final CategoriaAviso inicial;

  static Future<void> mostrar(
    BuildContext context, {
    CategoriaAviso inicial = CategoriaAviso.reposicion,
  }) => showDialog<void>(
    context: context,
    builder: (_) => NotificacionesPanel(inicial: inicial),
  );

  @override
  ConsumerState<NotificacionesPanel> createState() =>
      _NotificacionesPanelState();
}

class _NotificacionesPanelState extends ConsumerState<NotificacionesPanel> {
  late CategoriaAviso _cat = widget.inicial;

  @override
  void initState() {
    super.initState();
    // Al abrir el panel se renuevan los contadores de todas las categorías.
    Future.microtask(() {
      if (mounted) ref.read(avisosNotifierProvider.notifier).refrescar();
    });
  }

  ContadorAviso _contador(EstadoAvisos e, CategoriaAviso c) => switch (c) {
    CategoriaAviso.reposicion => e.reposicion,
    CategoriaAviso.compras => e.compras,
    CategoriaAviso.cotizaciones => e.cotizaciones,
    CategoriaAviso.pedidosWeb => e.pedidosWeb,
    CategoriaAviso.pedidosWebPorVencer => e.pedidosWebPorVencer,
  };

  String? _conteo(ContadorAviso c) {
    if (c.total != null) return '${c.total}${c.desactualizado ? '*' : ''}';
    return c.cargando ? null : '?';
  }

  @override
  Widget build(BuildContext context) {
    final e = ref.watch(estadoAvisosProvider);
    final visibles = [
      for (final c in CategoriaAviso.values)
        if ((c != CategoriaAviso.cotizaciones || e.cotizacionesAccesibles) &&
            ((c != CategoriaAviso.pedidosWeb &&
                    c != CategoriaAviso.pedidosWebPorVencer) ||
                e.modulosWebActivos))
          c,
    ];
    final actual = visibles.contains(_cat) ? _cat : visibles.first;
    return AppDialog(
      titulo: 'Notificaciones',
      ancho: 1040,
      altoMax: MediaQuery.sizeOf(context).height * .9,
      child: SizedBox(
        height: (MediaQuery.sizeOf(context).height * .9 - 120).clamp(
          320.0,
          720.0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final c in visibles)
                    _Pestana(
                      texto: c.titulo,
                      conteo: _conteo(_contador(e, c)),
                      activa: c == actual,
                      onTap: () => setState(() => _cat = c),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _ListaAvisos(key: ValueKey(actual), categoria: actual),
            ),
          ],
        ),
      ),
    );
  }
}

class _Pestana extends StatelessWidget {
  const _Pestana({
    required this.texto,
    required this.conteo,
    required this.activa,
    required this.onTap,
  });
  final String texto;
  final String? conteo;
  final bool activa;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: activa ? Tk.primario : Colors.transparent,
            width: 2,
          ),
        ),
      ),
      child: Row(
        children: [
          Text(
            texto,
            style: TextStyle(
              fontWeight: activa ? FontWeight.w700 : FontWeight.w500,
              color: activa ? Tk.primario : Tk.textoMedio,
            ),
          ),
          if (conteo != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: activa ? Tk.primario : Tk.textoSuave,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                conteo!,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

class _ListaAvisos extends ConsumerStatefulWidget {
  const _ListaAvisos({super.key, required this.categoria});
  final CategoriaAviso categoria;

  @override
  ConsumerState<_ListaAvisos> createState() => _ListaAvisosState();
}

class _ListaAvisosState extends ConsumerState<_ListaAvisos> {
  final _buscar = TextEditingController();
  final _umbral = TextEditingController(text: _umbralInicial);
  Timer? _deb;
  int _pagina = 1;
  int? _proveedorId;
  List<OpcionCombo> _proveedores = const [];
  PaginaAvisos? _datos;
  String? _error;
  bool _cargando = true;
  int _seq = 0;

  CategoriaAviso get _c => widget.categoria;
  bool get _usaProveedor =>
      _c == CategoriaAviso.reposicion || _c == CategoriaAviso.compras;
  bool get _usaUmbral =>
      _c == CategoriaAviso.compras ||
      _c == CategoriaAviso.cotizaciones ||
      _c == CategoriaAviso.pedidosWebPorVencer;
  String get _etiquetaUmbral =>
      _c == CategoriaAviso.compras ? 'Días mínimos' : 'Horas de anticipación';

  static String get _umbralInicial => '';

  @override
  void initState() {
    super.initState();
    _umbral.text = _c == CategoriaAviso.compras
        ? '0'
        : '$horasAnticipacionAvisos';
    _cargar();
    if (_usaProveedor) {
      ref
          .read(articulosRepositoryProvider)
          .proveedoresCombo()
          .then((l) => mounted ? setState(() => _proveedores = l) : null)
          .catchError((_) {});
    }
  }

  @override
  void dispose() {
    _deb?.cancel();
    _buscar.dispose();
    _umbral.dispose();
    super.dispose();
  }

  Map<String, dynamic> _filtros() {
    final f = <String, dynamic>{};
    final t = _buscar.text.trim();
    if (t.isNotEmpty) f['filtro'] = t.length > 100 ? t.substring(0, 100) : t;
    if (_usaProveedor && (_proveedorId ?? 0) > 0) {
      f['proveedorId'] = _proveedorId;
    }
    if (_usaUmbral) {
      final n = int.tryParse(_umbral.text.trim());
      if (_c == CategoriaAviso.compras) {
        f['diasMinimos'] = (n ?? 0).clamp(0, 36500);
      } else {
        f['horasAnticipacion'] = (n ?? horasAnticipacionAvisos).clamp(1, 8760);
      }
    }
    return f;
  }

  Future<void> _cargar([int? pagina]) async {
    if (pagina != null) _pagina = pagina;
    final n = ++_seq;
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final r = await ref
          .read(avisosRepositoryProvider)
          .listar(_c.ruta, pagina: _pagina, filtros: _filtros());
      if (!mounted || n != _seq) return;
      setState(() {
        _datos = r;
        _cargando = false;
      });
    } on ApiException catch (e) {
      if (!mounted || n != _seq) return;
      setState(() {
        _error = e.statusCode == 403
            ? 'No tiene permiso para consultar estos avisos.'
            : e.message;
        _cargando = false;
      });
    }
  }

  void _refiltrar() {
    _deb?.cancel();
    _deb = Timer(const Duration(milliseconds: 350), () => _cargar(1));
  }

  // -------------------------------------------------------------- acciones

  Future<void> _verArticulo(Map<String, dynamic> m) async {
    final id = (m['articuloId'] as num?)?.toInt();
    if (id == null) return;
    try {
      final d = await ref.read(articulosRepositoryProvider).porId(id);
      if (!mounted) return;
      await abrirModal(
        context,
        ArticuloDialog(id: id, detalle: d, tipo: entero(d['tipo'])),
      );
      if (mounted) {
        ref.read(avisosNotifierProvider.notifier).refrescar();
        _cargar();
      }
    } on ApiException catch (e) {
      ref.read(avisoProvider.notifier).error(e.message);
    }
  }

  Future<void> _verCompra(Map<String, dynamic> m) async {
    final id = (m['compraId'] as num?)?.toInt();
    if (id == null) return;
    final repo = ref.read(comprasRepositoryProvider);
    try {
      final saldo = await repo.recepcionPendiente(id);
      final datos = await repo.porId(id);
      if (!mounted) return;
      await abrirModal(
        context,
        DocumentoDialog(
          tipo: 0,
          id: id,
          detalle: datos,
          editable: saldo.editable,
        ),
      );
      if (mounted) _cargar();
    } on ApiException catch (e) {
      ref.read(avisoProvider.notifier).error(e.message);
    }
  }

  Future<void> _recibir(Map<String, dynamic> m) async {
    final id = (m['compraId'] as num?)?.toInt();
    if (id == null) return;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => RecepcionDialog(compraId: id, tipo: 0),
    );
    if (ok == true && mounted) {
      ref.read(avisosNotifierProvider.notifier).refrescar();
      _cargar();
    }
  }

  List<Widget> _acciones(Map<String, dynamic> m) => switch (_c) {
    CategoriaAviso.reposicion => [
      _Accion('Ver artículo', FontAwesomeIcons.eye, () => _verArticulo(m)),
    ],
    CategoriaAviso.compras => [
      _Accion('Ver', FontAwesomeIcons.eye, () => _verCompra(m)),
      _Accion('Recibir', FontAwesomeIcons.boxOpen, () => _recibir(m)),
    ],
    _ => const [],
  };

  // ----------------------------------------------------------------- vista

  Widget _filtrosUi() => Padding(
    padding: const EdgeInsets.fromLTRB(0, 10, 0, 6),
    child: Wrap(
      spacing: 10,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 260,
          child: TextField(
            controller: _buscar,
            maxLength: 100,
            onChanged: (_) => _refiltrar(),
            decoration: InputDecoration(
              isDense: true,
              counterText: '',
              prefixIcon: const Icon(Icons.search, size: 18),
              hintText: switch (_c) {
                CategoriaAviso.reposicion => 'Código o descripción',
                CategoriaAviso.compras => 'Número o proveedor',
                CategoriaAviso.cotizaciones => 'Número, cliente o contacto',
                _ => 'Pedido o cliente',
              },
              suffixIcon: _buscar.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close, size: 16),
                      onPressed: () {
                        _buscar.clear();
                        _cargar(1);
                      },
                    ),
            ),
          ),
        ),
        if (_usaProveedor)
          SizedBox(
            width: 240,
            child: DropdownButtonFormField<int?>(
              initialValue: _proveedorId,
              isExpanded: true,
              isDense: true,
              decoration: const InputDecoration(isDense: true),
              items: [
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('Todos los proveedores'),
                ),
                for (final p in _proveedores)
                  DropdownMenuItem<int?>(
                    value: p.id,
                    child: Text(p.texto, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) {
                _proveedorId = v;
                _cargar(1);
              },
            ),
          ),
        if (_usaUmbral)
          SizedBox(
            width: 170,
            child: TextField(
              controller: _umbral,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (_) => _refiltrar(),
              decoration: InputDecoration(
                isDense: true,
                labelText: _etiquetaUmbral,
              ),
            ),
          ),
        OutlinedButton.icon(
          onPressed: _cargando
              ? null
              : () {
                  ref.read(avisosNotifierProvider.notifier).refrescar();
                  _cargar();
                },
          icon: const FaIcon(FontAwesomeIcons.rotateRight, size: 13),
          label: const Text('Actualizar'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final cols = _columnas(_c);
    final d = _datos;
    final hayFiltros =
        _buscar.text.trim().isNotEmpty || (_proveedorId ?? 0) > 0;
    final vacio = switch (_c) {
      CategoriaAviso.reposicion => 'No hay artículos pendientes de reposición',
      CategoriaAviso.compras => 'No hay compras pendientes de recibir',
      CategoriaAviso.cotizaciones => 'No hay cotizaciones próximas a vencer',
      CategoriaAviso.pedidosWeb => 'No hay pedidos web nuevos',
      CategoriaAviso.pedidosWebPorVencer => 'No hay pedidos web por vencer',
    };
    final conAcciones = _acciones(const {}).isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(switch (_c) {
            CategoriaAviso.reposicion => 'Artículos cuya posición de inventario (existencia física − reservas + compras pendientes) está por debajo del punto de reorden.',
            CategoriaAviso.compras =>
              'Compras abiertas con cantidades pendientes de recibir.',
            CategoriaAviso.cotizaciones => 'Cotizaciones que vencen dentro de la ventana indicada. Se atienden en el POS.',
            CategoriaAviso.pedidosWeb =>
              'Pedidos web pendientes de atención. Se atienden en el POS.',
            CategoriaAviso.pedidosWebPorVencer => 'Pedidos web que vencen dentro de la ventana indicada. Se atienden en el POS.',
          }, style: const TextStyle(fontSize: 12, color: Tk.textoSuave)),
          if (d?.consultadoUtc != null)
            Text(
              'Consultado: ${fechaHoraHn(d!.consultadoUtc)}',
              style: const TextStyle(fontSize: 12, color: Tk.textoSuave),
            ),
          _filtrosUi(),
          if (_error != null)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              color: const Color(0xFFFDECEA),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _error!,
                      style: const TextStyle(color: Tk.peligro),
                    ),
                  ),
                  TextButton(
                    onPressed: _cargar,
                    child: const Text('Reintentar'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: _cargando && d == null
                ? const Center(child: CircularProgressIndicator())
                : (d == null || d.items.isEmpty)
                ? Center(
                    child: _error != null
                        ? const SizedBox.shrink()
                        : Text(
                            hayFiltros
                                ? 'No hay avisos que coincidan con la búsqueda'
                                : vacio,
                            style: const TextStyle(color: Tk.textoSuave),
                          ),
                  )
                : Opacity(
                    opacity: _cargando ? .5 : 1,
                    child: Column(
                      children: [
                        Container(
                          color: Tk.filaPar,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
                          ),
                          child: Row(
                            children: [
                              for (final c in cols)
                                Expanded(
                                  flex: c.flex,
                                  child: Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: Text(
                                      c.titulo,
                                      textAlign: c.derecha
                                          ? TextAlign.right
                                          : TextAlign.left,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              if (conAcciones) const SizedBox(width: 170),
                            ],
                          ),
                        ),
                        Expanded(
                          child: ListView.separated(
                            itemCount: d.items.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1, color: Tk.bordeSuave),
                            itemBuilder: (_, i) {
                              final m = d.items[i];
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 8,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    for (var k = 0; k < cols.length; k++)
                                      Expanded(
                                        flex: cols[k].flex,
                                        child: Padding(
                                          padding: const EdgeInsets.only(
                                            right: 8,
                                          ),
                                          child: Text(
                                            cols[k].texto(m),
                                            textAlign: cols[k].derecha
                                                ? TextAlign.right
                                                : TextAlign.left,
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: k == 0
                                                  ? FontWeight.w600
                                                  : FontWeight.w400,
                                            ),
                                          ),
                                        ),
                                      ),
                                    if (conAcciones)
                                      SizedBox(
                                        width: 170,
                                        child: Wrap(
                                          alignment: WrapAlignment.end,
                                          spacing: 6,
                                          children: _acciones(m),
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
          if (d != null && d.totalItems > 0)
            PiePaginas(
              texto:
                  'Página ${d.currentPage} de ${d.totalPages < 1 ? 1 : d.totalPages} · ${d.totalItems} ${hayFiltros ? 'avisos filtrados' : 'avisos'}',
              pagina: d.currentPage,
              paginas: d.totalPages,
              cargando: _cargando,
              alCambiar: _cargar,
            ),
        ],
      ),
    );
  }
}

class _Accion extends StatelessWidget {
  const _Accion(this.texto, this.icono, this.onTap);
  final String texto;
  final FaIconData icono;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onTap,
    style: OutlinedButton.styleFrom(
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 8),
    ),
    icon: FaIcon(icono, size: 12),
    label: Text(texto, style: const TextStyle(fontSize: 12)),
  );
}
