import 'dart:math';

import 'package:cloudrs_core/auth/auth_controller.dart';
import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/avisos_host.dart';
import 'package:cloudrs_core/ui/dialogo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/articulos_repository.dart';
import '../../data/compras_repository.dart';
import '../../data/formato.dart';
import '../../ui/catalogo/catalogo_ui.dart';
import '../articulos/articulos_tabs.dart';
import 'series_local.dart';

/// Entregas conservadas hasta tener resultado (equivale al `sessionStorage` de la web):
/// clave `usuario.compra` → solicitud con su UUID y contenido, para reintentar idéntica.
class SolicitudesPendientes
    extends Notifier<Map<String, Map<String, dynamic>>> {
  @override
  Map<String, Map<String, dynamic>> build() => {};

  void guardar(String clave, Map<String, dynamic> s) =>
      state = {...state, clave: s};

  void quitar(String clave) {
    final n = {...state}..remove(clave);
    state = n;
  }
}

final solicitudesPendientesProvider =
    NotifierProvider<SolicitudesPendientes, Map<String, Map<String, dynamic>>>(
      SolicitudesPendientes.new,
    );

String _uuid() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  String h(int i) => b[i].toRadixString(16).padLeft(2, '0');
  return '${h(0)}${h(1)}${h(2)}${h(3)}-${h(4)}${h(5)}-${h(6)}${h(7)}-${h(8)}${h(9)}-${h(10)}${h(11)}${h(12)}${h(13)}${h(14)}${h(15)}';
}

class _Captura {
  _Captura(double cant) : cantidad = TextEditingController(text: _fmt(cant));
  final TextEditingController cantidad;
  List<String> series = [];
  double get valor => double.tryParse(cantidad.text.trim()) ?? 0;
  static String _fmt(double v) =>
      v == 0 ? '0' : (v == v.truncateToDouble() ? '${v.toInt()}' : '$v');
}

/// Recepción de una compra / ingreso o procesamiento de una salida (`RecepcionCompraComponent`).
/// Devuelve `true` si se registró alguna entrega (para recargar el listado).
class RecepcionDialog extends ConsumerStatefulWidget {
  const RecepcionDialog({
    super.key,
    required this.compraId,
    required this.tipo,
  });
  final int compraId;
  final int tipo;

  @override
  ConsumerState<RecepcionDialog> createState() => _RecepcionDialogState();
}

class _RecepcionDialogState extends ConsumerState<RecepcionDialog> {
  RecepcionPendiente? _saldo;
  List<DetallePendiente> _filas = [];
  final Map<int, _Captura> _caps = {};
  final _referencia = TextEditingController();
  final _consultar = TextEditingController();
  Map<String, dynamic>? _solicitud;
  Comprobante? _comprobante;
  String _error = '';
  final Map<int, double> _existencias = {};
  HistorialRecepciones? _historial;
  String _historialError = '';
  bool _cargandoHistorial = false, _saldoVigente = false;
  bool _cargando = false, _enviando = false, _puedeRevisar = false;
  bool _huboRecepcion = false;
  late final String _actor;

  bool get _esSalida => widget.tipo == 3;
  String get _clave => '$_actor.${widget.compraId}';
  bool get _bloqueada => _enviando || _cargando || _solicitud != null;
  bool get _salidaConSerie =>
      _esSalida && (_saldo?.detalles.any((d) => d.requiereSerie) ?? false);
  bool get _solicitudContieneSerie =>
      _esSalida &&
      _solicitud != null &&
      ((_solicitud!['detalles'] as List).any(
        (d) =>
            _saldo?.detalles
                .where(
                  (p) => p.detalleId == d['transaccionInventarioDetalleId'],
                )
                .any((p) => p.requiereSerie) ??
            false,
      ));

  @override
  void initState() {
    super.initState();
    _actor = '${ref.read(authControllerProvider).usuario?.id ?? ''}';
    _solicitud = ref.read(solicitudesPendientesProvider)[_clave];
    _referencia.text = (_solicitud?['referencia'] as String?) ?? '';
    _refrescarSaldo();
    _cargarHistorial(1);
  }

  @override
  void dispose() {
    _referencia.dispose();
    _consultar.dispose();
    for (final c in _caps.values) {
      c.cantidad.dispose();
    }
    super.dispose();
  }

  Future<void> _cargarHistorial(int pagina) async {
    if (_cargandoHistorial) return;
    setState(() {
      _cargandoHistorial = true;
      _historialError = '';
    });
    try {
      final h = await ref
          .read(comprasRepositoryProvider)
          .historial(widget.compraId, pagina);
      if (mounted) setState(() => _historial = h);
    } on ApiException catch (e) {
      if (mounted) setState(() => _historialError = e.message);
    } finally {
      if (mounted) setState(() => _cargandoHistorial = false);
    }
  }

  Future<void> _refrescarSaldo() async {
    setState(() {
      _cargando = true;
      _saldoVigente = false;
    });
    try {
      final s = await ref
          .read(comprasRepositoryProvider)
          .recepcionPendiente(widget.compraId);
      if (!mounted) return;
      setState(() {
        _saldo = s;
        _saldoVigente = true;
        _filas = s.detalles
            .where((d) => !_esSalida || !d.requiereSerie)
            .toList();
        for (final d in _filas) {
          if (_caps[d.detalleId] == null) {
            final cons = (_solicitud?['detalles'] as List?)
                ?.cast<Map>()
                .where(
                  (x) => x['transaccionInventarioDetalleId'] == d.detalleId,
                )
                .firstOrNull;
            final c = _Captura((cons?['cantidad'] as num?)?.toDouble() ?? 0);
            c.cantidad.addListener(() {
              if (mounted) setState(() {});
            });
            c.series = [...((cons?['series'] as List?)?.cast<String>() ?? [])];
            _caps[d.detalleId] = c;
          }
        }
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  String? get _validacion {
    if (_saldo == null || !_saldoVigente) {
      return 'Consulte el saldo del documento.';
    }
    if (_referencia.text.length > 100) {
      return 'La referencia admite hasta 100 caracteres.';
    }
    final activas = _filas.where((f) {
      final c = _caps[f.detalleId];
      return c != null && (c.valor != 0 || c.series.isNotEmpty);
    }).toList();
    if (activas.isEmpty || activas.length > 200) {
      return 'Seleccione entre 1 y 200 líneas para esta entrega.';
    }
    final vistas = <String>{};
    for (final f in activas) {
      final c = _caps[f.detalleId]!;
      final cant = c.valor;
      final e = validarCantidad(cant, f.requiereSerie, f.cantidadPendiente);
      if (e != null) return e;
      if (cant <= 0 ||
          ((cant * 100) - (cant * 100).roundToDouble()).abs() > 0.000001) {
        return 'La cantidad debe ser positiva y tener hasta dos decimales.';
      }
      if (!f.requiereSerie && c.series.isNotEmpty) {
        return 'Los artículos ordinarios no admiten series.';
      }
      if (f.requiereSerie) {
        if (cant > 1000) return 'Máximo 1000 series por línea.';
        final es = validarSeries(c.series, cant);
        if (es != null) return es;
        for (final s in c.series) {
          if (!vistas.add('${f.articuloId}|${normalizarSerie(s)}')) {
            return 'Hay series duplicadas del mismo artículo entre líneas.';
          }
        }
      }
    }
    return null;
  }

  Future<void> _confirmar() async {
    if (_enviando || _cargando || _solicitudContieneSerie) return;
    if (_solicitud == null && (_saldo?.estado != 0 || _validacion != null)) {
      return;
    }
    final ok = await confirmarDialogo(
      context,
      titulo: _esSalida ? 'Confirmar salida' : 'Confirmar recepción',
      mensaje: _esSalida
          ? 'Se aplicará esta salida y se reducirán las existencias. ¿Desea continuar?'
          : 'Se registrará esta entrega y se actualizarán las existencias. ¿Desea continuar?',
      confirmar: _esSalida ? 'Procesar salida' : 'Recibir Orden',
    );
    if (!ok || !mounted) return;
    if (_solicitud == null && (_validacion != null || _saldo?.estado != 0)) {
      return;
    }
    final pend = ref.read(solicitudesPendientesProvider.notifier);
    _solicitud ??= {
      'solicitudId': _uuid(),
      'referencia': _referencia.text.isEmpty ? null : _referencia.text,
      'detalles': [
        for (final f in _filas)
          if (_caps[f.detalleId]!.valor > 0)
            {
              'transaccionInventarioDetalleId': f.detalleId,
              'cantidad': _caps[f.detalleId]!.valor,
              'series': f.requiereSerie
                  ? _caps[f.detalleId]!.series.map(normalizarSerie).toList()
                  : <String>[],
            },
      ],
    };
    pend.guardar(_clave, _solicitud!);
    setState(() {
      _enviando = true;
      _error = '';
      _puedeRevisar = false;
    });
    final solicitud = _solicitud!;
    try {
      final c = await ref
          .read(comprasRepositoryProvider)
          .confirmarRecepcion(widget.compraId, solicitud);
      if (!mounted) return;
      if (c.compraId != widget.compraId ||
          c.solicitudId != solicitud['solicitudId']) {
        setState(() {
          _enviando = false;
          _error = 'Respuesta no confirmada: el comprobante no coincide con la entrega. Se conserva la solicitud.';
        });
        _refrescarSaldo();
        return;
      }
      pend.quitar(_clave);
      for (final k in _caps.values) {
        k.cantidad.dispose();
      }
      setState(() {
        _enviando = false;
        _comprobante = c;
        _solicitud = null;
        _huboRecepcion = true;
        _referencia.clear();
        _caps.clear();
      });
      _refrescarSaldo();
      _refrescarExistencias();
      _cargarHistorial(1);
    } on ApiException catch (e) {
      if (!mounted) return;
      const bloquean = ['CONFLICTO_CONCURRENCIA', 'SOLICITUD_REUTILIZADA'];
      final sinRespuesta = e.statusCode == null || (e.statusCode ?? 0) >= 500;
      setState(() {
        _enviando = false;
        _error = sinRespuesta
            ? 'Resultado no confirmado. Reintente la misma entrega: se conservaron el UUID y el contenido.'
            : e.message;
        _puedeRevisar =
            (const [400, 404, 409, 200].contains(e.statusCode)) &&
            !e.codigos.any(bloquean.contains);
      });
      if (e.statusCode == 409 || e.statusCode == 200) _refrescarSaldo();
    }
  }

  void _revisar() {
    if ((!_puedeRevisar && !_solicitudContieneSerie) || _enviando) return;
    ref.read(solicitudesPendientesProvider.notifier).quitar(_clave);
    setState(() {
      _solicitud = null;
      _puedeRevisar = false;
    });
  }

  Future<void> _verComprobante([int? id]) async {
    final rid = id ?? int.tryParse(_consultar.text.trim());
    if (rid == null || rid <= 0 || _enviando) return;
    try {
      final c = await ref.read(comprasRepositoryProvider).comprobante(rid);
      if (!mounted) return;
      if (c.compraId != widget.compraId) {
        setState(
          () => _error =
              'El comprobante no pertenece a esta compra o no está disponible.',
        );
        return;
      }
      setState(() => _comprobante = c);
      if (c.solicitudId == _solicitud?['solicitudId']) {
        ref.read(solicitudesPendientesProvider.notifier).quitar(_clave);
        setState(() {
          _solicitud = null;
          _caps.clear();
          _referencia.clear();
          _huboRecepcion = true;
        });
        _refrescarExistencias();
      }
      _refrescarSaldo();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _refrescarExistencias() async {
    final ids = {...?_saldo?.detalles.map((d) => d.articuloId)};
    for (final id in ids) {
      try {
        final a = await ref.read(articulosRepositoryProvider).porId(id);
        final c = a['cantidad'];
        if (!mounted) return;
        if (c is num) {
          setState(() => _existencias[id] = c.toDouble());
        } else {
          setState(
            () => _error = 'Recepción confirmada. No se pudo obtener la existencia actual; consulte el catálogo.',
          );
        }
      } on ApiException {
        if (mounted) {
          setState(
            () => _error = 'Recepción confirmada. No se pudieron actualizar todas las existencias; consulte el catálogo.',
          );
        }
      }
    }
  }

  // ---------------------------------------------------------------- UI
  Widget _linea(DetallePendiente f) {
    final c = _caps[f.detalleId];
    if (c == null) return const SizedBox.shrink();
    final err =
        validarCantidad(c.valor, f.requiereSerie, f.cantidadPendiente) ??
        (f.requiereSerie ? validarSeries(c.series, c.valor) : null);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: Tk.bordeSuave),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${f.codigo} — ${f.descripcion}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text('Ordenada: ${numeroFmt(f.cantidadOrdenada)}'),
              ),
              Expanded(
                child: Text(
                  'Recibida acumulada: ${numeroFmt(f.cantidadRecibida)}',
                ),
              ),
              Expanded(
                child: Text('Pendiente: ${numeroFmt(f.cantidadPendiente)}'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: 320,
            child: CampoTexto(
              etiqueta: 'Cantidad a recibir en esta operación',
              controller: c.cantidad,
              numerico: true,
              decimal: !f.requiereSerie,
              soloLectura: _bloqueada || _saldo?.estado != 0,
            ),
          ),
          if (f.requiereSerie)
            CapturaSeries(
              key: ValueKey('series-${f.detalleId}'),
              cantidad: c.valor,
              series: c.series,
              deshabilitada: _bloqueada || _saldo?.estado != 0,
              alCambiar: (s) => setState(() => c.series = s),
            ),
          if (err != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                err,
                style: const TextStyle(color: Tk.peligro, fontSize: 13),
              ),
            ),
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'El acumulado y el pendiente corresponden al último saldo consultado. La captura no modifica existencias hasta confirmar la entrega.',
              style: TextStyle(fontSize: 12, color: Tk.textoSuave),
            ),
          ),
        ],
      ),
    );
  }

  Widget _historialSec() {
    final h = _historial;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: Tk.bordeSuave),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Recepciones registradas',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              TextButton(
                onPressed: _cargandoHistorial
                    ? null
                    : () => _cargarHistorial(h?.pagina ?? 1),
                child: const Text('Actualizar'),
              ),
            ],
          ),
          if (_historialError.isNotEmpty)
            Text(
              _historialError,
              style: const TextStyle(color: Tk.peligro, fontSize: 13),
            ),
          if (_historialError.isEmpty &&
              (h == null || h.items.isEmpty) &&
              !_cargandoHistorial)
            const Text('Sin recepciones registradas por este flujo.'),
          if (h != null && h.items.isNotEmpty) ...[
            TablaSimple(
              encabezados: const [
                'ID',
                'Fecha',
                'Usuario',
                'Referencia',
                'Líneas',
                '',
              ],
              flex: const [1, 2, 1, 2, 1, 1],
              filas: [
                for (final r in h.items)
                  [
                    Text('${r.id}'),
                    Text(fechaHoraPlana(r.fecha)),
                    Text('${r.usuarioId}'),
                    Text(r.referencia ?? '—', overflow: TextOverflow.ellipsis),
                    Text('${r.lineas}'),
                    TextButton(
                      onPressed: _enviando ? null : () => _verComprobante(r.id),
                      child: const Text('Ver'),
                    ),
                  ],
              ],
            ),
            const SizedBox(height: 6),
            PiePaginas(
              texto:
                  'Página ${h.pagina} de ${h.paginas < 1 ? 1 : h.paginas} · ${h.total} recepciones',
              pagina: h.pagina,
              paginas: h.paginas,
              cargando: _cargandoHistorial,
              alCambiar: _cargarHistorial,
            ),
          ],
        ],
      ),
    );
  }

  Widget _comprobanteSec(Comprobante r) => Container(
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      border: Border.all(color: Tk.bordeSuave),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Recepción ${r.recepcionId} confirmada',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        ),
        Text('Documento: ${r.compraId} · ${fechaHoraPlana(r.fecha)}'),
        Text('Solicitud: ${r.solicitudId}'),
        if ((r.referencia ?? '').isNotEmpty) Text(r.referencia!),
        const SizedBox(height: 8),
        TablaSimple(
          encabezados: const [
            'Línea recepción',
            'Línea compra',
            'Cantidad',
            'Costo',
            'Series',
          ],
          filas: [
            for (final d in r.lineas)
              [
                Text('${d.detalleId}'),
                Text('${d.lineaCompra}'),
                Text(numeroFmt(d.cantidad)),
                Text(numeroFmt(d.costo)),
                Text(d.series.join(', '), overflow: TextOverflow.ellipsis),
              ],
          ],
        ),
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text(
            'La recepción no inicia la garantía.',
            style: TextStyle(fontSize: 12, color: Tk.textoSuave),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final saldo = _saldo;
    final val = _solicitud == null ? _validacion : null;
    final accionTitulo = _esSalida ? 'Procesar salida' : 'Recibir orden';
    final puedeConfirmar =
        !(_enviando ||
            _cargando ||
            _solicitudContieneSerie ||
            (_solicitud == null && (val != null || saldo?.estado != 0)));
    return AppDialog(
      titulo: '$accionTitulo ${saldo?.numero ?? ''}',
      ancho: 1000,
      onCerrar: () => Navigator.of(context).pop(_huboRecepcion),
      footer: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          BtnSecundario(
            'Cerrar',
            onPressed: _enviando
                ? null
                : () => Navigator.of(context).pop(_huboRecepcion),
          ),
          if (_puedeRevisar || _solicitudContieneSerie) ...[
            const SizedBox(width: 8),
            BtnSecundario(
              'Revisar captura rechazada',
              onPressed: _enviando ? null : _revisar,
            ),
          ],
          const SizedBox(width: 8),
          FilledButton(
            onPressed: puedeConfirmar ? _confirmar : null,
            child: Text(
              _solicitud != null
                  ? 'Reintentar misma entrega'
                  : (_esSalida ? 'Confirmar salida' : 'Confirmar entrega'),
            ),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_error.isNotEmpty) AlertaCat(_error),
          if (_salidaConSerie)
            const AlertaCat(
              'Las líneas serializadas de esta salida están bloqueadas; solo puede procesar artículos ordinarios.',
            ),
          if (_solicitud != null)
            AlertaCat(
              'Entrega ${_solicitud!['solicitudId']} conservada. Reintentar enviará exactamente el mismo contenido. No prepare otra entrega mientras el resultado sea incierto.',
              tipo: 'advertencia',
            ),
          if (saldo != null)
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'Estado: '),
                  TextSpan(
                    text: saldo.estadoRecepcion,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _cargando || _enviando ? null : _refrescarSaldo,
              child: const Text('Actualizar saldo'),
            ),
          ),
          for (final e in _existencias.entries)
            Text(
              'Artículo ${e.key} · Existencia actual: ${numeroFmt(e.value)}',
              style: const TextStyle(fontSize: 13),
            ),
          _historialSec(),
          const SizedBox(height: 12),
          SizedBox(
            width: 420,
            child: CampoTexto(
              etiqueta: 'Referencia de esta entrega',
              controller: _referencia,
              maxLength: 100,
              soloLectura: _bloqueada,
            ),
          ),
          const SizedBox(height: 8),
          if (_cargando && saldo == null)
            const Text(
              'Cargando saldo...',
              style: TextStyle(color: Tk.textoSuave),
            ),
          for (final f in _filas) _linea(f),
          if (val != null) Text(val, style: const TextStyle(color: Tk.peligro)),
          if (_comprobante != null) _comprobanteSec(_comprobante!),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              SizedBox(
                width: 300,
                child: CampoTexto(
                  etiqueta: 'ID de recepción para consultar',
                  controller: _consultar,
                  numerico: true,
                ),
              ),
              const SizedBox(width: 8),
              BtnSecundario(
                'Consultar comprobante',
                onPressed: _enviando ? null : _verComprobante,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Captura local de series por unidad (`CapturaSeriesComponent`).
class CapturaSeries extends StatefulWidget {
  const CapturaSeries({
    super.key,
    required this.cantidad,
    required this.series,
    required this.deshabilitada,
    required this.alCambiar,
  });
  final double cantidad;
  final List<String> series;
  final bool deshabilitada;
  final ValueChanged<List<String>> alCambiar;

  @override
  State<CapturaSeries> createState() => _CapturaSeriesState();
}

class _CapturaSeriesState extends State<CapturaSeries> {
  final _texto = TextEditingController();
  int? _editando;
  String _error = '';

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  int get _pendientes => widget.cantidad >= 0 && widget.cantidad.isFinite
      ? max(0, widget.cantidad.toInt() - widget.series.length)
      : 0;

  void _agregar() {
    if (widget.deshabilitada) return;
    final s = normalizarSerie(_texto.text);
    var e = validarCantidad(widget.cantidad, true) ?? '';
    if (e.isNotEmpty) {
      setState(() => _error = e);
      return;
    }
    if (s.isEmpty || s.length > 100) {
      e = 'La serie debe tener entre 1 y 100 caracteres.';
    } else if (widget.series.indexed.any(
      (x) => x.$1 != _editando && normalizarSerie(x.$2) == s,
    )) {
      e = 'Esta serie ya fue capturada para el artículo.';
    } else if (_editando == null && widget.series.length >= widget.cantidad) {
      e = 'Ya se capturaron todas las unidades. Quite una serie antes de agregar otra.';
    }
    if (e.isNotEmpty) {
      setState(() => _error = e);
      return;
    }
    final nuevas = [...widget.series];
    if (_editando == null) {
      nuevas.add(s);
    } else {
      nuevas[_editando!] = s;
    }
    widget.alCambiar(nuevas);
    _cancelar();
  }

  void _cancelar() => setState(() {
    _editando = null;
    _texto.clear();
    _error = '';
  });

  @override
  Widget build(BuildContext context) {
    final val = validarSeries(widget.series, widget.cantidad);
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        border: Border.all(color: Tk.bordeSuave),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Series por unidad',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const Text(
            'Preparación local. No consulta disponibilidad ni guarda movimientos.',
            style: TextStyle(fontSize: 12, color: Tk.textoSuave),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _texto,
                  enabled: !widget.deshabilitada,
                  onSubmitted: (_) => _agregar(),
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'Número de serie',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: widget.deshabilitada ? null : _agregar,
                child: Text(
                  _editando == null ? 'Agregar' : 'Aplicar corrección',
                ),
              ),
              if (_editando != null) ...[
                const SizedBox(width: 6),
                BtnSecundario(
                  'Cancelar',
                  onPressed: widget.deshabilitada ? null : _cancelar,
                ),
              ],
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              '${widget.series.length} de ${widget.cantidad.isFinite ? widget.cantidad.toInt() : 0} series capturadas · $_pendientes pendientes',
              style: const TextStyle(fontSize: 13),
            ),
          ),
          if (_error.isNotEmpty || val != null)
            Text(
              _error.isNotEmpty ? _error : val!,
              style: const TextStyle(color: Tk.peligro, fontSize: 13),
            ),
          for (final (i, s) in widget.series.indexed)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Tk.bordeSuave)),
              ),
              child: Row(
                children: [
                  Expanded(child: Text(s)),
                  TextButton(
                    onPressed: widget.deshabilitada
                        ? null
                        : () => setState(() {
                            _editando = i;
                            _texto.text = s;
                            _error = '';
                          }),
                    child: Text('Corregir'),
                  ),
                  TextButton(
                    onPressed: widget.deshabilitada
                        ? null
                        : () {
                            widget.alCambiar([
                              for (final (j, x) in widget.series.indexed)
                                if (j != i) x,
                            ]);
                            _cancelar();
                          },
                    child: const Text(
                      'Quitar',
                      style: TextStyle(color: Tk.peligro),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
