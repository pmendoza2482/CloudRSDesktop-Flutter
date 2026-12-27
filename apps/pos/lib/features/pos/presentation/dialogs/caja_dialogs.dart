import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/avisos_host.dart';
import '../../application/pos_controller.dart';
import '../../data/pos_models.dart';
import 'package:cloudrs_core/ui/dialogo.dart';

Future<bool> _confirmarUi(BuildContext context,
        {required String titulo,
        required String mensaje,
        String confirmar = 'Aceptar',
        String cancelar = 'Cancelar',
        bool advertencia = false}) =>
    confirmarDialogo(context,
        titulo: titulo, mensaje: mensaje, confirmar: confirmar, cancelar: cancelar, advertencia: advertencia);

// ---------------------------------------------------------------------------
// Abrir / Cerrar lote
// ---------------------------------------------------------------------------

enum _AccionLote { apertura, cierre, lote }

/// Modal "Abrir/Cerrar". `cierre` indica si ya hay un lote abierto (operación "Cerrar Lote").
Future<void> mostrarLoteDialog(BuildContext context) =>
    showDialog<void>(context: context, barrierDismissible: false, builder: (_) => const _LoteDialog());

class _LoteDialog extends ConsumerStatefulWidget {
  const _LoteDialog();

  @override
  ConsumerState<_LoteDialog> createState() => _LoteDialogState();
}

class _LoteDialogState extends ConsumerState<_LoteDialog> {
  _AccionLote _accion = _AccionLote.lote;
  bool _ocupado = false;

  PosController get _ctrl => ref.read(posControllerProvider.notifier);

  Future<void> _aceptar() async {
    if (_ocupado) return;
    switch (_accion) {
      case _AccionLote.apertura:
        await mostrarCantidadLote(context, apertura: true);
      case _AccionLote.cierre:
        await mostrarCantidadLote(context, apertura: false);
      case _AccionLote.lote:
        final cierre = ref.read(posControllerProvider).loteId != 0;
        setState(() => _ocupado = true);
        final creado = await _ctrl.ejecutarLote(
          cierre: cierre,
          ingresarCantidad: (ap) => mostrarCantidadLote(context, apertura: ap),
          confirmar: ({required titulo, required mensaje, confirmar = 'Aceptar', cancelar = 'Cancelar', advertencia = false}) =>
              _confirmarUi(context,
                  titulo: titulo, mensaje: mensaje, confirmar: confirmar, cancelar: cancelar, advertencia: advertencia),
        );
        if (!mounted) return;
        setState(() => _ocupado = false);
        if (creado) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final hayLote = ref.watch(posControllerProvider.select((s) => s.loteId != 0));
    Widget opcion(_AccionLote v, String texto) => RadioListTile<_AccionLote>(
          value: v,
          enabled: !_ocupado,
          title: Text(texto),
          dense: true,
          contentPadding: EdgeInsets.zero,
        );
    return AppDialog(
      titulo: 'Abrir/Cerrar',
      ancho: 480,
      bordePrimario: false,
      onCerrar: _ocupado ? null : () => Navigator.of(context).pop(),
      footer: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        BtnSecundario('Cancelar', onPressed: _ocupado ? null : () => Navigator.of(context).pop()),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: _ocupado ? null : _aceptar,
          child: _ocupado
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Text('Aceptar'),
        ),
      ]),
      child: RadioGroup<_AccionLote>(
        groupValue: _accion,
        onChanged: (x) => setState(() => _accion = x ?? _accion),
        child: Column(children: [
          opcion(_AccionLote.apertura, 'Introducir cantidades de apertura'),
          opcion(_AccionLote.cierre, 'Introducir cantidades de cierre'),
          opcion(_AccionLote.lote, hayLote ? 'Cerrar Lote' : 'Abrir Lote'),
        ]),
      ),
    );
  }
}

/// Modal "Cantidades Apertura/Cierre". Devuelve true si el total se guardó.
Future<bool> mostrarCantidadLote(BuildContext context, {required bool apertura}) async {
  final r = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _CantidadLoteDialog(apertura: apertura),
  );
  return r ?? false;
}

class _CantidadLoteDialog extends ConsumerStatefulWidget {
  const _CantidadLoteDialog({required this.apertura});
  final bool apertura;

  @override
  ConsumerState<_CantidadLoteDialog> createState() => _CantidadLoteDialogState();
}

class _CantidadLoteDialogState extends ConsumerState<_CantidadLoteDialog> {
  final _c = TextEditingController();
  bool _enviado = false, _guardando = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double? get _valor {
    final v = double.tryParse(_c.text.trim());
    return v != null && v.isFinite && v >= 0 ? v : null;
  }

  Future<void> _aceptar() async {
    setState(() => _enviado = true);
    final v = _valor;
    if (v == null || _guardando) return;
    setState(() => _guardando = true);
    final ok = await ref
        .read(posControllerProvider.notifier)
        .guardarCantidadLote(apertura: widget.apertura, total: v);
    if (!mounted) return;
    setState(() => _guardando = false);
    if (ok) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final etiqueta = widget.apertura ? 'apertura' : 'cierre';
    return AppDialog(
      titulo: widget.apertura ? 'Cantidades Apertura' : 'Cantidades Cierre',
      ancho: 440,
      bordePrimario: false,
      onCerrar: _guardando ? null : () => Navigator.of(context).pop(false),
      footer: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        BtnSecundario('Cancelar', onPressed: _guardando ? null : () => Navigator.of(context).pop(false)),
        const SizedBox(width: 8),
        FilledButton(onPressed: _guardando ? null : _aceptar, child: Text(_guardando ? 'Guardando...' : 'Aceptar')),
      ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(TextSpan(children: [
          TextSpan(text: 'Total de $etiqueta '),
          const TextSpan(text: '*', style: TextStyle(color: Color(0xFFB42318))),
        ])),
        const SizedBox(height: 6),
        TextField(
          controller: _c,
          autofocus: true,
          enabled: !_guardando,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _aceptar(),
          decoration: const InputDecoration(hintText: '0.00'),
        ),
        if (_enviado && _valor == null)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text('Ingrese un monto válido.', style: TextStyle(color: Color(0xFFB42318), fontSize: 12.8)),
          ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Movimientos de caja (F10)
// ---------------------------------------------------------------------------

/// Flujo completo: elegir tipo → formulario → (motivo) → cobro. Devuelve true si debe abrirse el cobro.
Future<bool> mostrarFlujoMovimiento(BuildContext context, WidgetRef ref) async {
  final ctrl = ref.read(posControllerProvider.notifier);
  final tipo = await showDialog<int>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _ElegirMovimientoDialog(),
  );
  if (tipo == null || !context.mounted) return false;
  ctrl.iniciarMovimiento(tipo);
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _FormularioMovimientoDialog(),
  );
  if (ok != true) {
    ctrl.cancelarMovimiento(); // el título no queda pegado (defecto de la web)
    return false;
  }
  return true;
}

class _ElegirMovimientoDialog extends StatefulWidget {
  const _ElegirMovimientoDialog();

  @override
  State<_ElegirMovimientoDialog> createState() => _ElegirMovimientoDialogState();
}

class _ElegirMovimientoDialogState extends State<_ElegirMovimientoDialog> {
  int? _sel;

  @override
  Widget build(BuildContext context) {
    Widget item(int id, String texto) => Material(
          color: _sel == id ? Tk.primario : Colors.white,
          child: InkWell(
            onTap: () => setState(() => _sel = id),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(border: Border.all(color: Tk.borde)),
              child: Text(texto, style: TextStyle(color: _sel == id ? Colors.white : Tk.texto)),
            ),
          ),
        );
    return AppDialog(
      titulo: 'Movimientos de Caja',
      ancho: 520,
      altoMax: MediaQuery.sizeOf(context).height * .6,
      footer: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        BtnSecundario('Cancelar', onPressed: () => Navigator.of(context).pop()),
        const SizedBox(width: 8),
        FilledButton(onPressed: _sel == null ? null : () => Navigator.of(context).pop(_sel), child: const Text('Aceptar')),
      ]),
      child: Column(children: [
        item(1, 'Introducir efectivo retirado'),
        item(2, 'Introducir gasto en efectivo'),
      ]),
    );
  }
}

class _FormularioMovimientoDialog extends ConsumerStatefulWidget {
  const _FormularioMovimientoDialog();

  @override
  ConsumerState<_FormularioMovimientoDialog> createState() => _FormularioMovimientoDialogState();
}

class _FormularioMovimientoDialogState extends ConsumerState<_FormularioMovimientoDialog> {
  final _cantidad = TextEditingController();
  final _a = TextEditingController();
  final _comentario = TextEditingController();
  bool _enviado = false;

  @override
  void dispose() {
    _cantidad.dispose();
    _a.dispose();
    _comentario.dispose();
    super.dispose();
  }

  MovimientoCaja get _m => ref.read(posControllerProvider).movimiento!;
  double get _monto => double.tryParse(_cantidad.text.trim()) ?? 0;

  bool get _valido {
    final m = _m;
    if (!(_monto > 0)) return false;
    if (m.motivoDescripcion.trim().isEmpty || m.flujoCajaTipoId == 0) return false;
    final com = _comentario.text.trim();
    if (com.isEmpty || com.length > 50) return false;
    final ben = _a.text.trim();
    if (m.esGasto && ben.isEmpty) return false;
    return ben.length <= 50;
  }

  Future<void> _buscarMotivo() async {
    final m = await showDialog<FlujoCajaTipo>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _MotivosDialog(tipo: _m.tipo),
    );
    if (m == null) return;
    ref.read(posControllerProvider.notifier).actualizarMovimiento(
        _m.copyWith(flujoCajaTipoId: m.id, motivoDescripcion: m.descripcion.trim()));
  }

  void _aceptar() {
    setState(() => _enviado = true);
    if (!_valido) return;
    ref.read(posControllerProvider.notifier).actualizarMovimiento(_m.copyWith(
          monto: _monto,
          comentario: _comentario.text.trim(),
          beneficiario: _a.text.trim(),
        ));
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final m = ref.watch(posControllerProvider.select((s) => s.movimiento));
    if (m == null) return const SizedBox.shrink();
    Widget fila(String etiqueta, Widget campo, {String? error, bool arriba = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: arriba ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
            SizedBox(width: 110, child: Text(etiqueta)),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                campo,
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(error, style: const TextStyle(color: Color(0xFFB42318), fontSize: 12.8)),
                  ),
              ]),
            ),
          ]),
        );
    return AppDialog(
      titulo: m.titulo,
      ancho: 560,
      onCerrar: () => Navigator.of(context).pop(false),
      footer: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        BtnSecundario('Cancelar', onPressed: () => Navigator.of(context).pop(false)),
        const SizedBox(width: 8),
        FilledButton(onPressed: _valido ? _aceptar : null, child: const Text('Aceptar')),
      ]),
      child: Column(children: [
        fila(
          'Cantidad:',
          TextField(
            controller: _cantidad,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(hintText: '0.00'),
          ),
          error: _enviado && !(_monto > 0) ? 'Requerido' : null,
        ),
        if (m.esGasto)
          fila(
            'A:',
            TextField(
              controller: _a,
              maxLength: 50,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(counterText: ''),
            ),
            error: _enviado && _a.text.trim().isEmpty ? 'Requerido' : null,
          ),
        fila(
          'Motivo:',
          // Solo lectura: la web permitía teclear pero luego fallaba sin un motivo elegido.
          Row(children: [
            Expanded(
              child: InputDecorator(
                decoration: const InputDecoration(),
                child: Text(m.motivoDescripcion, overflow: TextOverflow.ellipsis),
              ),
            ),
            const SizedBox(width: 6),
            Tooltip(
              message: 'Buscar',
              child: OutlinedButton(
                onPressed: _buscarMotivo,
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF667286),
                  side: const BorderSide(color: Color(0xFF667286)),
                  minimumSize: const Size(40, 38),
                ),
                child: const FaIcon(FontAwesomeIcons.magnifyingGlass, size: 14),
              ),
            ),
          ]),
          error: _enviado && m.motivoDescripcion.trim().isEmpty ? 'Requerido' : null,
        ),
        fila(
          'Comentario:',
          TextField(
            controller: _comentario,
            maxLength: 50,
            minLines: 2,
            maxLines: 2,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(counterText: ''),
          ),
          error: _enviado && _comentario.text.trim().isEmpty ? 'Requerido' : null,
          arriba: true,
        ),
      ]),
    );
  }
}

class _MotivosDialog extends ConsumerStatefulWidget {
  const _MotivosDialog({required this.tipo});
  final int tipo;

  @override
  ConsumerState<_MotivosDialog> createState() => _MotivosDialogState();
}

class _MotivosDialogState extends ConsumerState<_MotivosDialog> {
  final _filtro = TextEditingController();
  List<FlujoCajaTipo> _todos = const [];
  bool _cargando = true;
  int? _sel;

  @override
  void initState() {
    super.initState();
    ref.read(posControllerProvider.notifier).cargarMotivos(widget.tipo).then((r) {
      if (!mounted) return;
      setState(() {
        _todos = r ?? const [];
        _cargando = false;
      });
    });
  }

  @override
  void dispose() {
    _filtro.dispose();
    super.dispose();
  }

  List<FlujoCajaTipo> get _filtrados {
    final t = _filtro.text.trim().toLowerCase();
    if (t.isEmpty) return _todos;
    return _todos
        .where((m) =>
            m.id.toString().contains(t) ||
            m.descripcion.toLowerCase().contains(t) ||
            m.tipoDescripcion.toLowerCase().contains(t))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final filas = _filtrados;
    return AppDialog(
      titulo: 'Motivos',
      ancho: 900,
      altoMax: MediaQuery.sizeOf(context).height * .6,
      footer: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        BtnSecundario('Cancelar', onPressed: () => Navigator.of(context).pop()),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: _sel == null ? null : () => Navigator.of(context).pop(_todos.firstWhere((m) => m.id == _sel)),
          child: const Text('Aceptar'),
        ),
      ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 34,
          child: TextField(
            controller: _filtro,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              prefixIcon: const Padding(padding: EdgeInsets.all(8), child: Text('Consulta Código:')),
              prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
              suffixIcon: IconButton(
                tooltip: 'Limpiar',
                icon: const FaIcon(FontAwesomeIcons.xmark, size: 12),
                onPressed: _filtro.text.isEmpty ? null : () => setState(_filtro.clear),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          color: Tk.tablaHead,
          padding: const EdgeInsets.all(8),
          child: const Row(children: [
            SizedBox(width: 90, child: Text('Código', style: TextStyle(fontWeight: FontWeight.w700))),
            Expanded(child: Text('Descripción', style: TextStyle(fontWeight: FontWeight.w700))),
            SizedBox(width: 200, child: Text('Tipo', style: TextStyle(fontWeight: FontWeight.w700))),
          ]),
        ),
        if (!_cargando && filas.isEmpty)
          const Padding(padding: EdgeInsets.all(16), child: Center(child: Text('Sin datos'))),
        if (_cargando) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
        for (final m in filas)
          InkWell(
            onTap: () => setState(() => _sel = m.id),
            onDoubleTap: () => Navigator.of(context).pop(m),
            child: Container(
              color: m.id == _sel ? Tk.primarioSutil2 : null,
              padding: const EdgeInsets.all(8),
              decoration: m.id == _sel ? null : const BoxDecoration(border: Border(bottom: BorderSide(color: Tk.bordeSuave))),
              child: Row(children: [
                SizedBox(width: 90, child: Text('${m.id}')),
                Expanded(child: Text(m.descripcion)),
                SizedBox(width: 200, child: Text(m.tipoDescripcion)),
              ]),
            ),
          ),
      ]),
    );
  }
}
