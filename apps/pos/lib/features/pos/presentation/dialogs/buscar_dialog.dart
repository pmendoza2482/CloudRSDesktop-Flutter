import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/utils/money.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import '../../application/pos_controller.dart';
import '../../data/pos_models.dart';
import 'package:cloudrs_core/ui/dialogo.dart';

/// Buscador paginado reutilizable (artículos y clientes comparten comportamiento).
/// La búsqueda se dispara al escribir (con pausa breve para no saturar la API).
class _BuscadorPaginado<T> extends ConsumerStatefulWidget {
  const _BuscadorPaginado({
    required this.titulo,
    required this.placeholder,
    required this.cargar,
    required this.columnas,
    required this.celdas,
    required this.anchos,
    this.ancho = 900,
  });

  final String titulo, placeholder;
  final Future<Pagina<T>> Function(int pagina, int tamano, String? filtro) cargar;
  final List<String> columnas;
  final List<Widget> Function(T) celdas;
  final List<double?> anchos; // null = flexible
  final double ancho;

  @override
  ConsumerState<_BuscadorPaginado<T>> createState() => _BuscadorPaginadoState<T>();
}

class _BuscadorPaginadoState<T> extends ConsumerState<_BuscadorPaginado<T>> {
  static const _tamano = 10;
  final _termino = TextEditingController();
  Timer? _debounce;
  Pagina<T> _pagina = const Pagina(items: []);
  int _numero = 1;
  bool _cargando = false;
  int _peticion = 0;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _termino.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final mia = ++_peticion;
    setState(() => _cargando = true);
    try {
      final p = await widget.cargar(_numero, _tamano, _termino.text);
      if (!mounted || mia != _peticion) return;
      setState(() => _pagina = p);
    } on ApiException catch (e) {
      if (!mounted || mia != _peticion) return;
      ref.read(avisoProvider.notifier).error(e.message);
      setState(() => _pagina = const Pagina(items: []));
    } finally {
      if (mounted && mia == _peticion) setState(() => _cargando = false);
    }
  }

  void _buscar() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      _numero = 1;
      _cargar();
    });
  }

  void _ir(int n) {
    _numero = n;
    _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final totalPaginas = _pagina.totalPages < 1 ? 1 : _pagina.totalPages;
    return AppDialog(
      titulo: widget.titulo,
      ancho: widget.ancho,
      altoMax: MediaQuery.sizeOf(context).height * .75,
      footer: Row(
        children: [
          Text('Página $_numero de $totalPaginas'),
          const SizedBox(width: 8),
          Text('(Total: ${_pagina.totalItems})', style: const TextStyle(color: Color(0xFF667286))),
          const Spacer(),
          BtnSecundario('Anterior', onPressed: (_numero <= 1 || _cargando) ? null : () => _ir(_numero - 1)),
          const SizedBox(width: 6),
          BtnSecundario('Siguiente', onPressed: (_numero >= totalPaginas || _cargando) ? null : () => _ir(_numero + 1)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _termino,
            autofocus: true,
            onChanged: (_) => _buscar(),
            decoration: InputDecoration(
              prefixText: 'Buscar  ',
              hintText: widget.placeholder,
              suffixIcon: IconButton(
                tooltip: 'Limpiar',
                icon: const Icon(Icons.close, size: 16),
                onPressed: (_cargando || _termino.text.isEmpty)
                    ? null
                    : () {
                        _termino.clear();
                        _numero = 1;
                        _cargar();
                      },
              ),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            color: Tk.tablaHead,
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
            child: Row(children: [
              for (var i = 0; i < widget.columnas.length; i++)
                _celda(widget.anchos[i], Text(widget.columnas[i], style: const TextStyle(fontWeight: FontWeight.w700))),
              const SizedBox(width: 110),
            ]),
          ),
          const Divider(height: 1, color: Tk.borde),
          if (_cargando && _pagina.items.isEmpty)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
          else if (_pagina.items.isEmpty)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No hay resultados para mostrar')))
          else
            for (final item in _pagina.items)
              InkWell(
                onDoubleTap: () => Navigator.of(context).pop(item),
                child: Container(
                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Tk.bordeSuave))),
                  padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                  child: Row(children: [
                    for (var i = 0; i < widget.columnas.length; i++) _celda(widget.anchos[i], widget.celdas(item)[i]),
                    SizedBox(
                      width: 110,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(context).pop(item),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Tk.primario,
                            side: const BorderSide(color: Color(0xFF1F4E8C)),
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            minimumSize: const Size(0, 30),
                            textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                          child: const Text('Seleccionar'),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
        ],
      ),
    );
  }

  Widget _celda(double? ancho, Widget w) => ancho == null ? Expanded(child: w) : SizedBox(width: ancho, child: w);
}

Text _t(String s, {bool derecha = false}) => Text(s, textAlign: derecha ? TextAlign.right : TextAlign.left);

/// F2 — Buscar artículos. Devuelve el artículo elegido.
Future<ArticuloLista?> mostrarBuscarArticulo(BuildContext context, WidgetRef ref) {
  final repo = ref.read(posRepositoryProvider);
  return showDialog<ArticuloLista>(
    context: context,
    builder: (_) => _BuscadorPaginado<ArticuloLista>(
      titulo: 'Buscar artículos',
      placeholder: 'Código, descripción...',
      cargar: repo.buscarArticulos,
      columnas: const ['Código', 'Descripción', 'Cantidad', 'Precio'],
      anchos: const [130, null, 90, 110],
      celdas: (a) => [
        _t(a.codigo),
        _t(a.descripcion),
        _t(_fmtNum(a.cantidad), derecha: true),
        _t(formatoMoneda(a.precio), derecha: true),
      ],
    ),
  );
}

/// F7 — Buscar clientes. Devuelve el cliente elegido.
Future<Cliente?> mostrarBuscarCliente(BuildContext context, WidgetRef ref) {
  final repo = ref.read(posRepositoryProvider);
  return showDialog<Cliente>(
    context: context,
    builder: (_) => _BuscadorPaginado<Cliente>(
      titulo: 'Buscar clientes',
      placeholder: 'Número de cuenta, nombres, apellidos...',
      ancho: 760,
      cargar: repo.buscarClientes,
      columnas: const ['Número de cuenta', 'Cliente'],
      anchos: const [170, null],
      celdas: (c) => [_t(c.numeroCuenta), _t(c.nombreCompleto)],
    ),
  );
}

String _fmtNum(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
