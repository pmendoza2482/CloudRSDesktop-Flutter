import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cloudrs_core/network/api_exception.dart';
import '../../application/pos_controller.dart';
import '../../data/pos_models.dart';
import '../../domain/cart_line.dart';
import 'package:cloudrs_core/ui/dialogo.dart';

/// Captura de series de un artículo serializado (`Selector de unidades serializadas`).
class SeriesDialog extends ConsumerStatefulWidget {
  const SeriesDialog({super.key, required this.linea});
  final CartLine linea;

  @override
  ConsumerState<SeriesDialog> createState() => _SeriesDialogState();
}

class _SeriesDialogState extends ConsumerState<SeriesDialog> {
  final _input = TextEditingController();
  final _foco = FocusNode();
  List<SerieDisponible> _disponibles = [];
  int _pagina = 1, _totalPaginas = 1;
  bool _cargando = false;
  String _error = '';

  CartLine get _l => widget.linea;
  double get _esperadas => _l.cantidad.abs();

  @override
  void initState() {
    super.initState();
    _cargar(1);
  }

  @override
  void dispose() {
    _input.dispose();
    _foco.dispose();
    super.dispose();
  }

  Future<void> _cargar(int pagina) async {
    if (_cargando) return;
    setState(() => _cargando = true);
    try {
      final r = await ref.read(posRepositoryProvider).seriesDisponibles(_l.articuloId, page: pagina, size: 20);
      if (!mounted) return;
      if (!r.success || r.data == null) {
        setState(() => _error = r.message ?? 'No fue posible consultar las unidades disponibles.');
      } else {
        setState(() {
          _disponibles = r.data!.items;
          _pagina = r.data!.currentPage;
          _totalPaginas = r.data!.totalPages;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  /// `agregarSerieEscaneada`.
  Future<void> _agregar() async {
    final numero = _input.text.replaceAll(RegExp(r'^ +| +$'), '');
    setState(() => _error = '');
    if (numero.isEmpty || numero.length > 100 || _cargando) return;
    if (_l.series.length >= _esperadas) {
      setState(() => _error = 'La línea ya tiene ${_esperadas.toInt()} series seleccionadas.');
      return;
    }
    final lineas = ref.read(posControllerProvider).lineas;
    if (lineas.any((d) => d.articuloId == _l.articuloId && d.series.any((s) => s.numeroSerie == numero))) {
      setState(() => _error = 'La serie ya fue seleccionada en este carrito.');
      return;
    }
    setState(() => _cargando = true);
    try {
      final r = await ref.read(posRepositoryProvider).seriesDisponibles(_l.articuloId, numeroSerie: numero, page: 1, size: 100);
      if (!mounted) return;
      final coincidencias = (r.data?.items ?? const <SerieDisponible>[]).where((s) => s.numeroSerie == numero).toList();
      if (!r.success || coincidencias.length != 1) {
        setState(() => _error = r.message ?? 'La serie no está disponible para este artículo.');
        return;
      }
      final serie = coincidencias.first;
      if (lineas.any((d) => d.series.any((s) => s.articuloSerieId == serie.articuloSerieId))) {
        setState(() => _error = 'La serie ya fue seleccionada en este carrito.');
        return;
      }
      _l.series.add(SerieDisponible(articuloSerieId: serie.articuloSerieId, numeroSerie: serie.numeroSerie));
      ref.read(posControllerProvider.notifier).seriesCambiaron();
      _input.clear();
      setState(() => _cargando = false);
      await _cargar(_pagina);
      _foco.requestFocus();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  void _quitar(SerieDisponible s) {
    _l.series.removeWhere((x) => x.articuloSerieId == s.articuloSerieId);
    ref.read(posControllerProvider.notifier).seriesCambiaron();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final devolucion = ref.watch(posControllerProvider.select((s) => s.modoDevolucion));
    final faltan = _l.series.length != _esperadas;
    String n(double v) => v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2);

    return AppDialog(
      titulo: 'Series — ${_l.descripcion}',
      ancho: 860,
      bordePrimario: false,
      onCerrar: () => Navigator.of(context).pop(),
      footer: Align(alignment: Alignment.centerRight, child: BtnSecundario('Cerrar', onPressed: () => Navigator.of(context).pop())),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${_l.series.length} de ${n(_esperadas)} series capturadas',
              style: TextStyle(color: faltan ? const Color(0xFFB42318) : null)),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _input,
                focusNode: _foco,
                autofocus: true,
                maxLength: 100,
                enabled: !_cargando && !devolucion,
                onSubmitted: (_) => _agregar(),
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'Escanee o escriba la serie y presione Enter',
                  counterText: '',
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: (_cargando || _input.text.trim().isEmpty) ? null : _agregar,
              child: const Text('Agregar'),
            ),
          ]),
          if (_error.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(10),
              width: double.infinity,
              decoration: BoxDecoration(
                color: const Color(0xFFFDECEA),
                border: Border.all(color: const Color(0xFFF1AEB5)),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(_error, style: const TextStyle(color: Color(0xFF7C1810))),
            ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _seleccionadas()),
              const SizedBox(width: 16),
              Expanded(child: _disponiblesPanel()),
            ],
          ),
        ],
      ),
    );
  }

  Widget _seleccionadas() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Seleccionadas', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (_l.series.isEmpty)
            _fila(const Text('Ninguna unidad seleccionada', style: TextStyle(color: Color(0xFF667286)))),
          for (final s in _l.series)
            _fila(
              Row(children: [
                Expanded(child: Text('${s.numeroSerie}  ID ${s.articuloSerieId}')),
                OutlinedButton(
                  onPressed: () => _quitar(s),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFB42318),
                    side: const BorderSide(color: Color(0xFFB42318)),
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text('Quitar'),
                ),
              ]),
              peligro: s.invalidada,
            ),
        ],
      );

  Widget _disponiblesPanel() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Expanded(child: Text('Disponibles consultadas', style: TextStyle(fontWeight: FontWeight.w700))),
            BtnSecundario('Actualizar', onPressed: _cargando ? null : () => _cargar(_pagina)),
          ]),
          const Text('Consultar no reserva la unidad; verifique físicamente la serie antes de capturarla.',
              style: TextStyle(fontSize: 12, color: Color(0xFF667286))),
          const SizedBox(height: 8),
          if (!_cargando && _disponibles.isEmpty)
            _fila(const Text('Sin unidades disponibles en esta página', style: TextStyle(color: Color(0xFF667286)))),
          for (final s in _disponibles) _fila(Text('${s.numeroSerie}  ID ${s.articuloSerieId}')),
          const SizedBox(height: 8),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            BtnSecundario('Anterior', onPressed: (_cargando || _pagina <= 1) ? null : () => _cargar(_pagina - 1)),
            Text('Página $_pagina de $_totalPaginas', style: const TextStyle(fontSize: 12)),
            BtnSecundario('Siguiente', onPressed: (_cargando || _pagina >= _totalPaginas) ? null : () => _cargar(_pagina + 1)),
          ]),
        ],
      );

  Widget _fila(Widget child, {bool peligro = false}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: peligro ? const Color(0xFFFDECEA) : Colors.white,
          border: Border.all(color: const Color(0xFFDDE3EB)),
        ),
        child: child,
      );
}
