import 'dart:async';

import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/dialogo.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../../data/catalogos_repository.dart';
import '../admin_ui.dart';
import 'catalogo_ui.dart';

/// Columna de una tabla de catálogo. [orden] devuelve la clave de ordenamiento (cliente);
/// sin ella la columna no es ordenable.
class ColumnaCat<T> {
  const ColumnaCat({
    required this.titulo,
    required this.celda,
    this.orden,
    this.flex = 1,
    this.centrada = false,
  });
  final String titulo;
  final Widget Function(T item) celda;
  final Comparable<Object?> Function(T item)? orden;
  final int flex;
  final bool centrada;

  /// Columna de texto simple.
  static ColumnaCat<T> texto<T>(
    String titulo,
    String Function(T) valor, {
    int flex = 1,
    bool ordenable = true,
  }) => ColumnaCat<T>(
    titulo: titulo,
    flex: flex,
    celda: (i) => Text(valor(i), overflow: TextOverflow.ellipsis),
    orden: ordenable ? (i) => valor(i).toLowerCase() : null,
  );

  /// Columna con casilla de solo lectura.
  static ColumnaCat<T> casilla<T>(String titulo, bool Function(T) valor) =>
      ColumnaCat<T>(
        titulo: titulo,
        centrada: true,
        celda: (i) => IgnorePointer(
          child: Checkbox(
            value: valor(i),
            onChanged: (_) {},
            visualDensity: VisualDensity.compact,
          ),
        ),
      );
}

/// Pantalla de catálogo estándar: barra de acciones (Nuevo / Propiedades / Eliminar),
/// búsqueda con retardo, tabla ordenable, selección de fila y paginación servidor.
class CatalogoPage<T> extends ConsumerStatefulWidget {
  const CatalogoPage({
    super.key,
    required this.titulo,
    required this.columnas,
    required this.cargar,
    required this.idDe,
    required this.textoNuevo,
    required this.textoPropiedades,
    required this.textoEliminar,
    this.permisoCrear,
    this.permisoEditar,
    this.permisoEliminar,
    this.permisoCopiar,
    this.textoCopiar = 'Copiar',
    this.copiar,
    this.placeholderBusqueda,
    this.nuevo,
    this.editar,
    this.eliminar,
    this.vacio = 'No hay datos',
    this.extras,
    this.filtroExtra,
    this.recargar,
  });

  final String titulo;
  final List<ColumnaCat<T>> columnas;
  final Future<Pagina<T>> Function(int pagina, String? filtro) cargar;
  final int Function(T item) idDe;

  /// Textos de los botones y de los permisos configurables (p. ej. "Nuevo impuesto").
  final String textoNuevo, textoPropiedades, textoEliminar;

  /// `null` = botón no configurable con el modo seguridad (p. ej. Seguridad > Usuarios).
  final String? permisoCrear, permisoEditar, permisoEliminar, permisoCopiar;

  /// Botón opcional "Copiar" (Artículos): abre el alta con los datos del seleccionado.
  final String textoCopiar;
  final Future<bool> Function(BuildContext context, T item)? copiar;

  /// `null` = sin cuadro de búsqueda.
  final String? placeholderBusqueda;

  /// Abren el modal correspondiente; devuelven `true` si hubo cambios (recarga la lista).
  final Future<bool> Function(BuildContext context)? nuevo;
  final Future<bool> Function(BuildContext context, T item)? editar;

  /// Elimina el registro (la web solo implementa esto en Mensaje Artículos).
  final Future<bool> Function(BuildContext context, T item)? eliminar;
  final String vacio;

  /// Botones adicionales de la barra (p. ej. "Recibir orden"); reciben la fila seleccionada.
  final List<Widget> Function(
    T? seleccion,
    List<T> items,
    Future<void> Function() recargar,
  )?
  extras;

  /// Control a la derecha del cuadro de búsqueda (p. ej. Abiertas / Cerradas).
  final Widget? filtroExtra;

  /// Al notificar, vuelve a la página 1 y recarga (cambio de un filtro externo).
  final Listenable? recargar;

  @override
  ConsumerState<CatalogoPage<T>> createState() => _CatalogoPageState<T>();
}

class _CatalogoPageState<T> extends ConsumerState<CatalogoPage<T>> {
  final _busqueda = TextEditingController();
  Timer? _debounce;
  List<T> _items = [];
  int _pagina = 1, _total = 0, _totalPaginas = 1;
  bool _cargando = false;
  String? _error;
  int? _seleccionado;
  int? _colOrden;
  bool _asc = true;
  String _ultimoFiltro = '';

  @override
  void initState() {
    super.initState();
    widget.recargar?.addListener(_filtroExterno);
    _cargar();
  }

  void _filtroExterno() {
    _pagina = 1;
    _cargar();
  }

  @override
  void dispose() {
    widget.recargar?.removeListener(_filtroExterno);
    _debounce?.cancel();
    _busqueda.dispose();
    super.dispose();
  }

  String? get _filtro {
    final t = _busqueda.text.trim();
    return t.isEmpty ? null : t;
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final p = await widget.cargar(_pagina, _filtro);
      if (!mounted) return;
      setState(() {
        _items = _ordenar(p.items);
        _total = p.total;
        _pagina = p.paginaActual;
        _totalPaginas = p.totalPaginas < 1 ? 1 : p.totalPaginas;
        if (_seleccionado != null &&
            !_items.any((e) => widget.idDe(e) == _seleccionado)) {
          _seleccionado = null;
        }
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      ref.read(avisoProvider.notifier).error(e.message);
      setState(() {
        _error = e.message;
        _items = [];
        _total = 0;
        _totalPaginas = 1;
      });
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  List<T> _ordenar(List<T> src) {
    final c = _colOrden;
    final clave = c == null ? null : widget.columnas[c].orden;
    if (clave == null) return src;
    final dir = _asc ? 1 : -1;
    final copia = [...src];
    copia.sort((a, b) => dir * Comparable.compare(clave(a), clave(b)));
    return copia;
  }

  void _ordenarPor(int i) {
    setState(() {
      if (_colOrden == i) {
        _asc = !_asc;
      } else {
        _colOrden = i;
        _asc = true;
      }
      _items = _ordenar(_items);
    });
  }

  void _alBuscar(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      final f = _busqueda.text.trim();
      if (f == _ultimoFiltro) return;
      _ultimoFiltro = f;
      _pagina = 1;
      _cargar();
    });
    setState(() {});
  }

  T? get _fila {
    for (final e in _items) {
      if (widget.idDe(e) == _seleccionado) return e;
    }
    return null;
  }

  Future<void> _nuevo() async {
    if (await widget.nuevo!(context) && mounted) _cargar();
  }

  Future<void> _editar() async {
    final f = _fila;
    if (f == null) return;
    if (await widget.editar!(context, f) && mounted) _cargar();
  }

  Future<void> _copiar() async {
    final f = _fila;
    if (f == null) return;
    if (await widget.copiar!(context, f) && mounted) _cargar();
  }

  Future<void> _eliminar() async {
    final f = _fila;
    if (f == null) return;
    if (await widget.eliminar!(context, f) && mounted) {
      _seleccionado = null;
      // Si la página quedó sin registros y no es la primera, retrocede una.
      if (_items.length == 1 && _pagina > 1) _pagina--;
      _cargar();
    }
  }

  @override
  Widget build(BuildContext context) {
    final haySel = _fila != null;
    return VeloCarga(
      cargando: _cargando,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_error != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8D7DA),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Color(0xFF842029)),
                ),
              ),
            Container(
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Tk.bordeSuave)),
              ),
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Text(
                    widget.titulo,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  const SepBarra(),
                  BotonBarra(
                    icono: FontAwesomeIcons.plus,
                    texto: widget.textoNuevo,
                    colorIcono: Tk.primario,
                    onPressed: widget.nuevo == null ? null : _nuevo,
                    permiso: widget.permisoCrear,
                    tituloPermiso: widget.textoNuevo,
                  ),
                  BotonBarra(
                    icono: FontAwesomeIcons.penToSquare,
                    texto: 'Propiedades',
                    colorIcono: Tk.primario,
                    onPressed: haySel && widget.editar != null ? _editar : null,
                    permiso: widget.permisoEditar,
                    tituloPermiso: widget.textoPropiedades,
                  ),
                  if (widget.copiar != null)
                    BotonBarra(
                      icono: FontAwesomeIcons.copy,
                      texto: 'Copiar',
                      colorIcono: Tk.primario,
                      onPressed: haySel ? _copiar : null,
                      permiso: widget.permisoCopiar,
                      tituloPermiso: widget.textoCopiar,
                    ),
                  const SepBarra(),
                  BotonBarra(
                    icono: FontAwesomeIcons.trash,
                    texto: 'Eliminar',
                    colorIcono: Tk.peligro,
                    onPressed: haySel && widget.eliminar != null
                        ? _eliminar
                        : null,
                    permiso: widget.permisoEliminar,
                    tituloPermiso: widget.textoEliminar,
                  ),
                  if (widget.extras != null)
                    ...widget.extras!(_fila, _items, _cargar),
                ],
              ),
            ),
            if (widget.placeholderBusqueda != null) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  SizedBox(
                    width: 520,
                    child: TextField(
                      controller: _busqueda,
                      onChanged: _alBuscar,
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: widget.placeholderBusqueda,
                        prefixIcon: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          child: Text(
                            'Buscar',
                            style: TextStyle(color: Tk.textoMedio),
                          ),
                        ),
                        prefixIconConstraints: const BoxConstraints(
                          minWidth: 0,
                          minHeight: 0,
                        ),
                        suffixIcon: IconButton(
                          tooltip: 'Limpiar',
                          onPressed: _busqueda.text.isEmpty || _cargando
                              ? null
                              : () {
                                  _busqueda.clear();
                                  _alBuscar('');
                                },
                          icon: const FaIcon(FontAwesomeIcons.xmark, size: 13),
                        ),
                      ),
                    ),
                  ),
                  if (widget.filtroExtra != null) ...[
                    const Spacer(),
                    widget.filtroExtra!,
                  ],
                ],
              ),
            ],
            const SizedBox(height: 10),
            Expanded(child: _tabla()),
            const SizedBox(height: 8),
            _pie(),
          ],
        ),
      ),
    );
  }

  Widget _tabla() {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: Tk.bordeSuave),
        color: Colors.white,
      ),
      child: Column(
        children: [
          Container(
            color: const Color(0xFFF1F3F6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                for (var i = 0; i < widget.columnas.length; i++)
                  Expanded(
                    flex: widget.columnas[i].flex,
                    child: _encabezado(i),
                  ),
              ],
            ),
          ),
          const Divider(height: 1, color: Tk.bordeSuave),
          Expanded(
            child: _items.isEmpty
                ? Center(
                    child: Text(
                      _cargando ? '' : widget.vacio,
                      style: const TextStyle(color: Tk.textoSuave),
                    ),
                  )
                : ListView.builder(
                    itemCount: _items.length,
                    itemBuilder: (_, i) => _fila2(_items[i], i),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _encabezado(int i) {
    final c = widget.columnas[i];
    final activo = _colOrden == i;
    final texto = Text(
      c.titulo,
      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
    );
    if (c.orden == null) {
      return Align(
        alignment: c.centrada ? Alignment.center : Alignment.centerLeft,
        child: texto,
      );
    }
    return Align(
      alignment: c.centrada ? Alignment.center : Alignment.centerLeft,
      child: InkWell(
        onTap: _cargando ? null : () => _ordenarPor(i),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            texto,
            const SizedBox(width: 6),
            FaIcon(
              !activo
                  ? FontAwesomeIcons.sort
                  : (_asc
                        ? FontAwesomeIcons.sortUp
                        : FontAwesomeIcons.sortDown),
              size: 11,
              color: activo ? Tk.primario : Tk.textoSuave,
            ),
          ],
        ),
      ),
    );
  }

  Widget _fila2(T item, int i) {
    final id = widget.idDe(item);
    final sel = id == _seleccionado;
    return InkWell(
      onTap: () => setState(() => _seleccionado = id),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: sel ? Tk.primarioSutil : (i.isOdd ? Tk.filaPar : Colors.white),
          border: const Border(bottom: BorderSide(color: Tk.bordeSuave)),
        ),
        child: Row(
          children: [
            for (final c in widget.columnas)
              Expanded(
                flex: c.flex,
                child: Align(
                  alignment: c.centrada
                      ? Alignment.center
                      : Alignment.centerLeft,
                  child: c.celda(item),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _pie() => Row(
    children: [
      Text(
        'Página $_pagina de $_totalPaginas',
        style: const TextStyle(fontSize: 14),
      ),
      const SizedBox(width: 8),
      Text(
        '(Total: $_total)',
        style: const TextStyle(fontSize: 14, color: Tk.textoSuave),
      ),
      if (_busqueda.text.isNotEmpty) ...[
        const SizedBox(width: 8),
        Text(
          'Filtrados: ${_items.length}',
          style: const TextStyle(fontSize: 14),
        ),
      ],
      const Spacer(),
      BtnSecundario(
        'Anterior',
        onPressed: _pagina <= 1 || _cargando
            ? null
            : () {
                _pagina--;
                _cargar();
              },
      ),
      const SizedBox(width: 6),
      BtnSecundario(
        'Siguiente',
        onPressed: _pagina >= _totalPaginas || _cargando
            ? null
            : () {
                _pagina++;
                _cargar();
              },
      ),
    ],
  );
}
