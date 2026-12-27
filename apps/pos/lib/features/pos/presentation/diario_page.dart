import 'package:cloudrs_core/ui/ticket_html.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import '../application/pos_controller.dart';
import '../data/pos_models.dart';
import '../data/ticket_printer.dart';
import 'package:cloudrs_core/ui/dialogo.dart';

/// `dd-MMM-yyyy hh:mm a` (pipe `btDateTime` de la web). Si no se puede interpretar, muestra el texto original.
String formatoFechaHora(String? iso) {
  if (iso == null || iso.trim().isEmpty) return '';
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  return DateFormat('dd-MMM-yyyy hh:mm a', 'en_US').format(d.toLocal()).replaceAll('AM', 'am').replaceAll('PM', 'pm');
}

/// Visor de Diarios (ruta `/diario?loteId=`): último recibo del lote o el que se busque.
class DiarioPage extends ConsumerStatefulWidget {
  const DiarioPage({super.key, required this.loteId});
  final int loteId;

  @override
  ConsumerState<DiarioPage> createState() => _DiarioPageState();
}

class _DiarioPageState extends ConsumerState<DiarioPage> {
  DiarioTicket? _diario;
  bool _cargando = false;
  bool _imprimiendo = false;

  @override
  void initState() {
    super.initState();
    _cargarUltimo();
  }

  Future<void> _cargarUltimo() async {
    setState(() => _cargando = true);
    await _cargar(() => ref.read(posRepositoryProvider).ultimoDiarioPorLote(widget.loteId),
        sinDatos: 'No hay recibos para este lote.');
  }

  Future<void> _cargar(Future<dynamic> Function() f, {String sinDatos = 'No fue posible obtener el ticket.'}) async {
    final aviso = ref.read(avisoProvider.notifier);
    setState(() => _cargando = true);
    try {
      final r = await f();
      if (!mounted) return;
      if (r.success != true || r.data == null) {
        aviso.error((r.message as String?) ?? sinDatos);
        setState(() => _diario = null);
      } else {
        setState(() => _diario = r.data as DiarioTicket);
      }
    } on ApiException catch (e) {
      aviso.error(e.message);
      if (mounted) setState(() => _diario = null);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _buscar() async {
    final fila = await showDialog<DiarioFila>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _BuscarDiariosDialog(),
    );
    if (fila == null || !mounted) return;
    await _cargar(() => ref.read(posRepositoryProvider).diarioPorId(fila.diario));
  }

  Future<void> _imprimir() async {
    final d = _diario;
    final aviso = ref.read(avisoProvider.notifier);
    if (d == null || d.ticketHtml.isEmpty) {
      aviso.error('No hay un recibo para imprimir.');
      return;
    }
    if (_imprimiendo) return;
    setState(() => _imprimiendo = true);
    try {
      final nombre = ref.read(posControllerProvider).terminal?.impresora1Nombre ?? '';
      await ref.read(ticketPrinterProvider).imprimir(impresora: nombre.isEmpty ? null : nombre, ticketHtml: d.ticketHtml);
    } on UnsupportedError catch (e) {
      aviso.error(e.message ?? 'No fue posible imprimir el recibo.');
    } catch (_) {
      aviso.error('No fue posible imprimir el recibo.');
    } finally {
      if (mounted) setState(() => _imprimiendo = false);
    }
  }

  Future<void> _exportarPdf() async {
    final d = _diario;
    final aviso = ref.read(avisoProvider.notifier);
    if (d == null || d.ticketHtml.isEmpty) {
      aviso.error('No hay un recibo para exportar.');
      return;
    }
    try {
      final bytes = await ref.read(ticketPrinterProvider).aPdf(d.ticketHtml);
      await guardarYAbrirPdf('Recibo-${d.diarioId}.pdf', bytes);
    } catch (_) {
      aviso.error('No fue posible exportar el recibo a PDF.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _diario;
    return Scaffold(
      backgroundColor: Tk.fondo,
      body: Column(children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: Tk.bordeSuave))),
          child: Row(children: [
            const Expanded(child: Text('Visor de Diarios', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600))),
            OutlinedButton(onPressed: _buscar, child: const Text('Buscar')),
            const SizedBox(width: 8),
            BtnSecundario('Volver', onPressed: () => Navigator.of(context).pop()),
            const SizedBox(width: 8),
            FilledButton(onPressed: _imprimiendo ? null : _imprimir, child: Text(_imprimiendo ? 'Imprimiendo...' : 'Imprimir')),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: d == null || d.ticketHtml.isEmpty ? null : _exportarPdf,
              style: OutlinedButton.styleFrom(foregroundColor: Tk.bootstrapDanger, side: const BorderSide(color: Tk.bootstrapDanger)),
              child: const Text('Exportar PDF'),
            ),
          ]),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(width: 320, child: _info(d)),
              const SizedBox(width: 16),
              Expanded(child: _vista(d)),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _info(DiarioTicket? d) {
    Widget kv(String k, String v) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 100, child: Text(k, style: const TextStyle(color: Tk.textoSuave))),
            Expanded(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w600))),
          ]),
        );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Tk.bordeSuave), borderRadius: BorderRadius.circular(8)),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Información de recibo:', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          kv('Terminal:', d == null ? '' : '${d.terminalNumero}'),
          kv('Lote:', d == null ? '' : '${d.loteId}'),
          kv('Transacción:', d == null ? '' : tipoTransaccionDiario(d.tipoTransaccion)),
          kv('Número:', d == null ? '' : '${d.referenciaId}'),
          kv('Cajero:', d?.usuario ?? ''),
          kv('Fecha:', formatoFechaHora(d?.fechaTransaccion)),
          kv('Cliente:', d?.nombreCliente ?? ''),
        ]),
      ),
    );
  }

  Widget _vista(DiarioTicket? d) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Tk.bordeSuave), borderRadius: BorderRadius.circular(8)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Vista preliminar:', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        Expanded(
          child: _cargando
              ? const Center(child: Text('Cargando...'))
              : (d == null || d.ticketHtml.isEmpty)
                  ? const Center(child: Text('No hay recibos', style: TextStyle(color: Tk.textoSuave)))
                  : SingleChildScrollView(
                      child: Center(
                        child: Container(
                          width: 420,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(border: Border.all(color: Tk.bordeSuave)),
                          child: TicketHtml(d.ticketHtml),
                        ),
                      ),
                    ),
        ),
      ]),
    );
  }
}

class _BuscarDiariosDialog extends ConsumerStatefulWidget {
  const _BuscarDiariosDialog();

  @override
  ConsumerState<_BuscarDiariosDialog> createState() => _BuscarDiariosDialogState();
}

class _BuscarDiariosDialogState extends ConsumerState<_BuscarDiariosDialog> {
  static final _iso = DateFormat('yyyy-MM-dd');
  DateTime _inicio = DateTime.now();
  DateTime _fin = DateTime.now();
  bool _resultados = false, _cargando = false;
  List<DiarioFila> _diarios = const [];
  final _filtro = TextEditingController();

  @override
  void dispose() {
    _filtro.dispose();
    super.dispose();
  }

  Future<void> _elegirFecha(bool inicio) async {
    final f = await showDatePicker(
      context: context,
      initialDate: inicio ? _inicio : _fin,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (f != null) setState(() => inicio ? _inicio = f : _fin = f);
  }

  Future<void> _aceptar() async {
    final aviso = ref.read(avisoProvider.notifier);
    final ini = _iso.format(_inicio), fin = _iso.format(_fin);
    if (ini.compareTo(fin) > 0) {
      aviso.error('La fecha de inicio no puede ser mayor que la fecha final.');
      return;
    }
    setState(() => _cargando = true);
    try {
      final r = await ref.read(posRepositoryProvider).buscarDiarios(ini, fin);
      if (!mounted) return;
      if (!r.success) {
        aviso.error(r.message ?? 'No fue posible obtener los diarios.');
        setState(() => _diarios = const []);
      } else {
        setState(() {
          _diarios = r.data ?? const [];
          _filtro.clear();
          _resultados = true;
        });
      }
    } on ApiException catch (e) {
      aviso.error(e.message);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  List<DiarioFila> get _filtrados {
    final t = _filtro.text.trim().toLowerCase();
    if (t.isEmpty) return _diarios;
    return _diarios
        .where((d) =>
            d.cliente.toLowerCase().contains(t) ||
            '${d.referenciaId}'.contains(t) ||
            '${d.diario}'.contains(t) ||
            '${d.loteId}'.contains(t))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      titulo: 'Buscar diarios',
      ancho: 860,
      altoMax: MediaQuery.sizeOf(context).height * .7,
      footer: Row(mainAxisAlignment: MainAxisAlignment.start, children: [
        if (_resultados) ...[
          BtnSecundario('Volver', onPressed: () => setState(() => _resultados = false)),
          const SizedBox(width: 8),
        ],
        BtnSecundario('Cerrar', onPressed: () => Navigator.of(context).pop()),
        if (!_resultados) ...[
          const SizedBox(width: 8),
          FilledButton(onPressed: _cargando ? null : _aceptar, child: const Text('Aceptar')),
        ],
      ]),
      child: _resultados ? _tabla() : _fechas(),
    );
  }

  Widget _fechas() => Row(children: [
        const Text('Inicio '),
        OutlinedButton(onPressed: () => _elegirFecha(true), child: Text(_iso.format(_inicio))),
        const SizedBox(width: 16),
        const Text('Final '),
        OutlinedButton(onPressed: () => _elegirFecha(false), child: Text(_iso.format(_fin))),
      ]);

  Widget _tabla() {
    final filas = _filtrados;
    Widget celda(String t, {double? w, bool b = false}) {
      final txt = Text(t, overflow: TextOverflow.ellipsis, style: b ? const TextStyle(fontWeight: FontWeight.w700) : null);
      return w == null ? Expanded(child: txt) : SizedBox(width: w, child: txt);
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: 34,
        child: TextField(
          controller: _filtro,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(hintText: 'Cliente, diario, referencia, lote...', prefixText: 'Filtrar  '),
        ),
      ),
      const SizedBox(height: 8),
      Container(
        color: Tk.tablaHead,
        padding: const EdgeInsets.all(8),
        child: Row(children: [
          celda('Terminal', w: 70, b: true),
          celda('Transacción', w: 150, b: true),
          celda('Referencia', w: 90, b: true),
          celda('Cliente', b: true),
          celda('Fecha', w: 170, b: true),
          const SizedBox(width: 110),
        ]),
      ),
      if (_cargando) const Padding(padding: EdgeInsets.all(16), child: Center(child: Text('Cargando diarios...'))),
      if (!_cargando && filas.isEmpty)
        const Padding(padding: EdgeInsets.all(16), child: Center(child: Text('Sin resultados'))),
      for (final d in filas)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Tk.bordeSuave))),
          child: Row(children: [
            celda('${d.terminal}', w: 70),
            celda(tipoTransaccionDiario(d.transaccion), w: 150),
            celda('${d.referenciaId}', w: 90),
            celda(d.cliente),
            celda(formatoFechaHora(d.fecha), w: 170),
            SizedBox(
              width: 110,
              child: OutlinedButton(onPressed: () => Navigator.of(context).pop(d), child: const Text('Seleccionar')),
            ),
          ]),
        ),
    ]);
  }
}
