import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/avisos_host.dart';
import 'package:cloudrs_core/utils/money.dart';
import 'package:cloudrs_core/auth/auth_controller.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import '../../application/pos_controller.dart';
import '../../data/pos_models.dart';
import '../../domain/permisos_pos.dart';
import '../diario_page.dart';
import 'package:cloudrs_core/ui/dialogo.dart';

Future<bool> _confirmar(BuildContext context,
        {required String titulo,
        required String mensaje,
        String confirmar = 'Aceptar',
        String cancelar = 'Cancelar',
        bool advertencia = false}) =>
    confirmarDialogo(context,
        titulo: titulo, mensaje: mensaje, confirmar: confirmar, cancelar: cancelar, advertencia: advertencia);

Confirmar _confirmador(BuildContext context) => (
        {required titulo, required mensaje, confirmar = 'Aceptar', cancelar = 'Cancelar', advertencia = false}) =>
    _confirmar(context, titulo: titulo, mensaje: mensaje, confirmar: confirmar, cancelar: cancelar, advertencia: advertencia);

// ---------------------------------------------------------------------------
// Poner en espera
// ---------------------------------------------------------------------------

Future<void> mostrarEnEspera(BuildContext context) =>
    showDialog<void>(context: context, barrierDismissible: false, builder: (_) => const _EnEsperaDialog());

class _EnEsperaDialog extends ConsumerStatefulWidget {
  const _EnEsperaDialog();

  @override
  ConsumerState<_EnEsperaDialog> createState() => _EnEsperaDialogState();
}

class _EnEsperaDialogState extends ConsumerState<_EnEsperaDialog> {
  final _ref = TextEditingController();
  bool _enviado = false, _guardando = false;

  @override
  void dispose() {
    _ref.dispose();
    super.dispose();
  }

  Future<void> _confirmarEspera() async {
    setState(() => _enviado = true);
    if (_ref.text.trim().isEmpty || _guardando) return;
    setState(() => _guardando = true);
    final ok = await ref.read(posControllerProvider.notifier).ponerEnEspera(_ref.text);
    if (!mounted) return;
    setState(() => _guardando = false);
    if (ok) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      titulo: 'Poner en espera',
      ancho: 480,
      onCerrar: _guardando ? null : () => Navigator.of(context).pop(),
      footer: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        BtnSecundario('Cancelar', onPressed: _guardando ? null : () => Navigator.of(context).pop()),
        const SizedBox(width: 8),
        FilledButton(onPressed: _guardando ? null : _confirmarEspera, child: Text(_guardando ? 'Guardando...' : 'Aceptar')),
      ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Referencia'),
        const SizedBox(height: 6),
        TextField(
          controller: _ref,
          autofocus: true,
          maxLength: 200,
          enabled: !_guardando,
          onSubmitted: (_) => _confirmarEspera(),
          decoration: const InputDecoration(counterText: '', hintText: 'Nombre o referencia de la factura'),
        ),
        if (_enviado && _ref.text.trim().isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text('Requerido', style: TextStyle(color: Tk.bootstrapDanger, fontSize: 12.8)),
          ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Recuperar (F11)
// ---------------------------------------------------------------------------

Future<void> mostrarRecuperar(BuildContext context) =>
    showDialog<void>(context: context, barrierDismissible: false, builder: (_) => const _RecuperarDialog());

enum _Vista { opciones, fechas, resultados, espera }

class _RecuperarDialog extends ConsumerStatefulWidget {
  const _RecuperarDialog();

  @override
  ConsumerState<_RecuperarDialog> createState() => _RecuperarDialogState();
}

class _RecuperarDialogState extends ConsumerState<_RecuperarDialog> {
  static final _iso = DateFormat('yyyy-MM-dd');
  _Vista _vista = _Vista.opciones;
  String? _opcion;
  bool _ocupado = false;

  // devolución
  DateTime _inicio = DateTime.now(), _fin = DateTime.now();
  Pagina<TransaccionListItem> _pagina = const Pagina(items: []);
  int _num = 1;
  final _filtroTx = TextEditingController();

  // espera
  List<FacturaEsperaItem> _espera = const [];
  FacturaEsperaItem? _sel;
  final _filtroEsp = TextEditingController();
  FacturaEsperaRecuperada? _pendienteLocal;

  PosController get _ctrl => ref.read(posControllerProvider.notifier);

  @override
  void dispose() {
    _filtroTx.dispose();
    _filtroEsp.dispose();
    super.dispose();
  }

  bool get _puedeEspera => ref.read(authControllerProvider).tiene(PermisosPos.enEspera);

  // ---- navegación
  Future<void> _aceptarOpcion() async {
    if (_opcion == 'espera') {
      if (!_puedeEspera) {
        ref.read(avisoProvider.notifier).error('No tienes permiso para facturas en espera (${PermisosPos.enEspera}).');
        return;
      }
      setState(() {
        _vista = _Vista.espera;
        _sel = null;
        _filtroEsp.clear();
      });
      _pendienteLocal = await _ctrl.esperaPendienteLocal();
      await _cargarEspera();
    } else if (_opcion == 'devolucion') {
      setState(() => _vista = _Vista.fechas);
    }
  }

  // ---- devolución
  Future<void> _elegirFecha(bool inicio) async {
    final f = await showDatePicker(
        context: context, initialDate: inicio ? _inicio : _fin, firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (f != null) setState(() => inicio ? _inicio = f : _fin = f);
  }

  Future<void> _buscarTx(int pagina) async {
    final ini = _iso.format(_inicio), fin = _iso.format(_fin);
    if (ini.compareTo(fin) > 0) {
      ref.read(avisoProvider.notifier).error('La fecha de inicio no puede ser mayor que la fecha final.');
      return;
    }
    setState(() => _ocupado = true);
    final r = await _ctrl.buscarTransacciones(ini, fin, pagina);
    if (!mounted) return;
    setState(() {
      _ocupado = false;
      if (r != null) {
        _pagina = r;
        _num = pagina;
        _filtroTx.clear();
        _vista = _Vista.resultados;
      }
    });
  }

  Future<void> _elegirTx(TransaccionListItem t) async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    final ok = await _ctrl.recuperarComoDevolucion(t, _confirmador(context));
    if (!mounted) return;
    setState(() => _ocupado = false);
    if (ok) Navigator.of(context).pop();
  }

  // ---- espera
  Future<void> _cargarEspera() async {
    setState(() => _ocupado = true);
    final r = await _ctrl.listarEspera();
    if (!mounted) return;
    setState(() {
      _ocupado = false;
      _espera = r ?? const [];
      if (_sel != null && !_espera.any((e) => e.id == _sel!.id)) _sel = null;
    });
  }

  Future<void> _recuperarEspera() async {
    final item = _sel;
    if (item == null || _ocupado) return;
    setState(() => _ocupado = true);
    final ok = await _ctrl.recuperarEspera(item, _confirmador(context));
    if (!mounted) return;
    setState(() => _ocupado = false);
    if (ok) {
      Navigator.of(context).pop();
    } else {
      _pendienteLocal = await _ctrl.esperaPendienteLocal();
      await _cargarEspera();
    }
  }

  Future<void> _reintentarLocal() async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    final ok = await _ctrl.reintentarEsperaPendiente(_confirmador(context));
    if (!mounted) return;
    setState(() => _ocupado = false);
    if (ok) Navigator.of(context).pop();
  }

  Future<void> _descartarEspera() async {
    final item = _sel;
    if (item == null || _ocupado) return;
    final ok = await _confirmar(context,
        titulo: 'Descartar factura en espera',
        mensaje: 'Se eliminará la factura en espera "${item.referencia}". Esta acción no se puede deshacer.',
        confirmar: 'Descartar',
        advertencia: true);
    if (!ok || !mounted) return;
    setState(() => _ocupado = true);
    final hecho = await _ctrl.descartarEspera(item.id);
    if (!mounted) return;
    if (hecho) _sel = null;
    await _cargarEspera();
  }

  String _fechaLocal(String utc) {
    final s = utc.trim();
    if (s.isEmpty) return '';
    return formatoFechaHora(RegExp(r'z$|[+-]\d{2}:?\d{2}$', caseSensitive: false).hasMatch(s) ? s : '${s}Z');
  }

  // ---- build
  @override
  Widget build(BuildContext context) {
    final cuerpo = switch (_vista) {
      _Vista.opciones => _opciones(),
      _Vista.fechas => _fechas(),
      _Vista.resultados => _resultados(),
      _Vista.espera => _esperaVista(),
    };
    return AppDialog(
      titulo: 'Recuperar',
      ancho: _vista == _Vista.opciones ? 560 : 960,
      altoMax: MediaQuery.sizeOf(context).height * .75,
      onCerrar: _ocupado ? null : () => Navigator.of(context).pop(),
      footer: _footer(),
      child: cuerpo,
    );
  }

  Widget _footer() {
    final volver = BtnSecundario('Volver', onPressed: _ocupado ? null : () => setState(() {
          _vista = _vista == _Vista.resultados ? _Vista.fechas : _Vista.opciones;
          if (_vista == _Vista.opciones) {
            _opcion = null;
            _sel = null;
          }
        }));
    final cerrar = BtnSecundario('Cerrar', onPressed: _ocupado ? null : () => Navigator.of(context).pop());
    const sep = SizedBox(width: 8);
    switch (_vista) {
      case _Vista.opciones:
        return Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          BtnSecundario('Cancelar', onPressed: () => Navigator.of(context).pop()),
          sep,
          FilledButton(onPressed: _opcion == null ? null : _aceptarOpcion, child: const Text('Aceptar')),
        ]);
      case _Vista.fechas:
        return Row(children: [
          volver,
          sep,
          cerrar,
          sep,
          FilledButton(onPressed: _ocupado ? null : () => _buscarTx(1), child: const Text('Aceptar')),
        ]);
      case _Vista.resultados:
        return Row(children: [volver, sep, cerrar]);
      case _Vista.espera:
        return Row(children: [
          volver,
          sep,
          cerrar,
          const Spacer(),
          OutlinedButton(
            onPressed: _sel == null || _ocupado ? null : _descartarEspera,
            style: OutlinedButton.styleFrom(foregroundColor: Tk.bootstrapDanger, side: const BorderSide(color: Tk.bootstrapDanger)),
            child: const Text('Descartar'),
          ),
          sep,
          FilledButton(onPressed: _sel == null || _ocupado ? null : _recuperarEspera, child: const Text('Recuperar')),
        ]);
    }
  }

  Widget _opciones() {
    final puedeEspera = ref.watch(authControllerProvider.select((a) => a.tiene(PermisosPos.enEspera)));
    Widget item(String id, String texto) => Material(
          color: _opcion == id ? Tk.primario : Colors.white,
          child: InkWell(
            onTap: () => setState(() => _opcion = id),
            onDoubleTap: () {
              setState(() => _opcion = id);
              _aceptarOpcion();
            },
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(border: Border.all(color: Tk.borde)),
              child: Text(texto, style: TextStyle(color: _opcion == id ? Colors.white : Tk.texto)),
            ),
          ),
        );
    return Column(children: [
      item('devolucion', 'Recuperar una transaccion para devolverla.'),
      if (puedeEspera) item('espera', 'Recuperar una transacción en espera.'),
    ]);
  }

  Widget _fechas() => Row(children: [
        const Text('Inicio '),
        OutlinedButton(onPressed: () => _elegirFecha(true), child: Text(_iso.format(_inicio))),
        const SizedBox(width: 16),
        const Text('Final '),
        OutlinedButton(onPressed: () => _elegirFecha(false), child: Text(_iso.format(_fin))),
      ]);

  Widget _celda(String t, {double? w, bool b = false, TextAlign a = TextAlign.left}) {
    final x = Text(t, textAlign: a, overflow: TextOverflow.ellipsis, style: b ? const TextStyle(fontWeight: FontWeight.w700) : null);
    return w == null ? Expanded(child: x) : SizedBox(width: w, child: x);
  }

  Widget _resultados() {
    final t = _filtroTx.text.trim().toLowerCase();
    final filas = t.isEmpty
        ? _pagina.items
        : _pagina.items
            .where((x) =>
                '${x.id}'.contains(t) ||
                x.clienteNombre.toLowerCase().contains(t) ||
                x.usuarioNombre.toLowerCase().contains(t) ||
                x.referencia.toLowerCase().contains(t))
            .toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: 34,
        child: TextField(
          controller: _filtroTx,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(hintText: 'Número, cliente, usuario, referencia...', prefixText: 'Filtrar  '),
        ),
      ),
      const SizedBox(height: 8),
      Container(
        color: Tk.tablaHead,
        padding: const EdgeInsets.all(8),
        child: Row(children: [
          _celda('Factura', w: 80, b: true),
          _celda('Fecha', w: 170, b: true),
          _celda('Cliente', b: true),
          _celda('Usuario', w: 120, b: true),
          _celda('Total', w: 110, b: true, a: TextAlign.right),
          const SizedBox(width: 100),
        ]),
      ),
      if (filas.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Center(child: Text('Sin resultados'))),
      for (final x in filas)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Tk.bordeSuave))),
          child: Row(children: [
            _celda('${x.id}', w: 80),
            _celda(formatoFechaHora(x.fechaTransaccion), w: 170),
            _celda(x.clienteNombre),
            _celda(x.usuarioNombre, w: 120),
            _celda(formatoMoneda(x.total), w: 110, a: TextAlign.right),
            SizedBox(
              width: 100,
              child: OutlinedButton(onPressed: _ocupado ? null : () => _elegirTx(x), child: const Text('Seleccionar')),
            ),
          ]),
        ),
      const SizedBox(height: 8),
      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        Text('Página $_num de ${_pagina.totalPages == 0 ? 1 : _pagina.totalPages} · ${_pagina.totalItems} registros'),
        const SizedBox(width: 12),
        BtnSecundario('Anterior', onPressed: _ocupado || _num <= 1 ? null : () => _buscarTx(_num - 1)),
        const SizedBox(width: 6),
        BtnSecundario('Siguiente', onPressed: _ocupado || _num >= _pagina.totalPages ? null : () => _buscarTx(_num + 1)),
      ]),
    ]);
  }

  Widget _esperaVista() {
    final t = _filtroEsp.text.trim().toLowerCase();
    final filas = t.isEmpty
        ? _espera
        : _espera
            .where((f) =>
                '${f.id}'.contains(t) ||
                f.referencia.toLowerCase().contains(t) ||
                (f.nombreCliente ?? '').toLowerCase().contains(t) ||
                (f.usuarioNombre ?? '').toLowerCase().contains(t) ||
                '${f.terminalId ?? ''}'.contains(t))
            .toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_pendienteLocal != null)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
              color: const Color(0xFFFDF3DC), border: Border.all(color: const Color(0xFFEBD08A)), borderRadius: BorderRadius.circular(6)),
          child: Row(children: [
            Expanded(
              child: Text(
                'La factura "${_pendienteLocal!.referencia}" ya fue consumida en el servidor pero no se pudo restaurar. Hay una copia local.',
                style: const TextStyle(color: Color(0xFF6B4800)),
              ),
            ),
            TextButton(onPressed: _ocupado ? null : _reintentarLocal, child: const Text('Reintentar restauración')),
          ]),
        ),
      SizedBox(
        height: 34,
        child: TextField(
          controller: _filtroEsp,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(hintText: 'Referencia, cliente, usuario, terminal...', prefixText: 'Filtrar  '),
        ),
      ),
      const SizedBox(height: 8),
      Container(
        color: Tk.tablaHead,
        padding: const EdgeInsets.all(8),
        child: Row(children: [
          _celda('Id', w: 60, b: true),
          _celda('Referencia', b: true),
          _celda('Cliente', w: 180, b: true),
          _celda('Usuario', w: 110, b: true),
          _celda('Term.', w: 50, b: true),
          _celda('Líneas', w: 60, b: true, a: TextAlign.right),
          _celda('Total', w: 100, b: true, a: TextAlign.right),
          _celda('Fecha', w: 170, b: true),
        ]),
      ),
      if (_ocupado && _espera.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Center(child: Text('Cargando...'))),
      if (!_ocupado && filas.isEmpty)
        const Padding(padding: EdgeInsets.all(16), child: Center(child: Text('No hay facturas en espera'))),
      for (final f in filas)
        InkWell(
          onTap: _ocupado ? null : () => setState(() => _sel = _sel?.id == f.id ? null : f),
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: _sel?.id == f.id ? Tk.primarioSutil2 : null,
              border: const Border(bottom: BorderSide(color: Tk.bordeSuave)),
            ),
            child: Row(children: [
              _celda('${f.id}', w: 60),
              _celda(f.referencia),
              _celda(f.nombreCliente ?? '', w: 180),
              _celda(f.usuarioNombre ?? '', w: 110),
              _celda('${f.terminalId ?? ''}', w: 50),
              _celda('${f.cantidadLineas}', w: 60, a: TextAlign.right),
              _celda(formatoMoneda(f.total), w: 100, a: TextAlign.right),
              _celda(_fechaLocal(f.fechaUtc), w: 170),
            ]),
          ),
        ),
    ]);
  }
}
