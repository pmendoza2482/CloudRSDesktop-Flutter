import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:printing/printing.dart';

import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/avisos_host.dart';
import 'package:cloudrs_core/utils/money.dart';
import 'package:cloudrs_core/auth/auth_controller.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import '../../application/pos_controller.dart';
import '../../data/cotizacion_models.dart';
import '../../data/cotizacion_pdf.dart';
import '../../data/ticket_printer.dart';
import '../../data/pos_repository.dart';
import '../../domain/cart_line.dart';
import 'package:cloudrs_core/ui/dialogo.dart';

/// Muestra "Guardar cotización" (con [borrador]) o el listado "Cotizaciones" (sin borrador).
/// Equivale a `<app-cotizaciones [enPos]="true">` del POS web.
Future<void> mostrarCotizaciones(BuildContext context, {CrearCotizacion? borrador, List<CartLine> lineas = const []}) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CotizacionesDialog(borrador: borrador, lineas: lineas),
    );

Confirmar _confirmador(BuildContext context) => (
        {required titulo, required mensaje, confirmar = 'Aceptar', cancelar = 'Cancelar', advertencia = false}) =>
    confirmarDialogo(context,
        titulo: titulo, mensaje: mensaje, confirmar: confirmar, cancelar: cancelar, advertencia: advertencia);

class _CotizacionesDialog extends ConsumerStatefulWidget {
  const _CotizacionesDialog({this.borrador, this.lineas = const []});
  final CrearCotizacion? borrador;
  final List<CartLine> lineas;

  @override
  ConsumerState<_CotizacionesDialog> createState() => _CotizacionesDialogState();
}

class _CotizacionesDialogState extends ConsumerState<_CotizacionesDialog> {
  PosRepository get _repo => ref.read(posRepositoryProvider);
  PosController get _ctrl => ref.read(posControllerProvider.notifier);

  CrearCotizacion? _borrador;
  late final double _totalEstimado = ref.read(posControllerProvider).total;

  // listado
  final _buscar = TextEditingController();
  String _estado = '';
  int _pageSize = 20;
  PaginaCotizaciones _pagina = const PaginaCotizaciones(currentPage: 1);
  int _secuencia = 0;

  // detalle
  Cotizacion? _documento;
  CotizacionRecuperada? _revision;
  final _motivo = TextEditingController();

  // formulario de guardado
  final _solicitante = TextEditingController();
  final _contacto = TextEditingController();
  final _observaciones = TextEditingController();
  final _dias = TextEditingController(text: '7');

  bool _ocupado = false;
  String _error = '';

  bool _permiso(String accion) => ref.read(authControllerProvider).tiene('cotizaciones.$accion');

  @override
  void initState() {
    super.initState();
    _borrador = widget.borrador;
    _solicitante.text = _borrador?.nombreCliente ?? '';
    if (_borrador == null && _permiso('consultar')) _cargar();
  }

  @override
  void dispose() {
    for (final c in [_buscar, _motivo, _solicitante, _contacto, _observaciones, _dias]) {
      c.dispose();
    }
    super.dispose();
  }

  // ------------------------------------------------------------------ API

  Future<T> _ejecutar<T>(Future<RespuestaApi<T>> req) async {
    final r = await req;
    if (!r.success || r.data == null) throw ApiException(r.message ?? 'La API no devolvió el documento.');
    return r.data as T;
  }

  String _mensaje(Object e) => e is ApiException ? e.message : 'No fue posible completar la operación.';

  /// Ejecuta una acción mostrando "Procesando…" y capturando el error (solo si sigue montado).
  Future<bool> _tarea(Future<void> Function() f, {String sufijoError = ''}) async {
    setState(() {
      _ocupado = true;
      _error = '';
    });
    var ok = true;
    try {
      await f();
    } catch (e) {
      ok = false;
      if (mounted) _error = '${_mensaje(e)}$sufijoError';
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
    return ok;
  }

  Future<void> _cargar([int page = 1]) async {
    if (!_permiso('consultar')) return;
    final seq = ++_secuencia;
    setState(() {
      _ocupado = true;
      _error = '';
    });
    try {
      final data = await _ejecutar(_repo.listarCotizaciones(_buscar.text, _estado, page, _pageSize));
      if (mounted && seq == _secuencia) _pagina = data;
    } catch (e) {
      if (mounted && seq == _secuencia) _error = _mensaje(e);
    } finally {
      if (mounted && seq == _secuencia) setState(() => _ocupado = false);
    }
  }

  Future<void> _ver(int id) async {
    if (_ocupado || !_permiso('consultar')) return;
    await _tarea(() async {
      _documento = await _ejecutar(_repo.cotizacion(id));
      _revision = null;
      _motivo.clear();
    });
  }

  void _volverListado() {
    if (_ocupado) return;
    setState(() {
      _documento = null;
      _revision = null;
      _motivo.clear();
      _error = '';
    });
  }

  Future<void> _recuperar() async {
    final c = _documento;
    if (c == null || _ocupado || !_permiso('consultar') || c.estadoVisible == 'Convertida') return;
    await _tarea(() async => _revision = await _ejecutar(_repo.recuperarCotizacion(c.id)));
  }

  Future<void> _cargarPos() async {
    final r = _revision;
    if (r == null || _ocupado || !_permiso('convertir') || !_permiso('consultar')) return;
    setState(() => _ocupado = true);
    final ok = await _ctrl.cargarCotizacionPos(r, _confirmador(context));
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(() => _ocupado = false);
    }
  }

  Future<void> _guardar() async {
    final b = _borrador;
    if (b == null || _ocupado || !_permiso('crear')) return;
    final dias = int.tryParse(_dias.text.trim());
    final nombre = _solicitante.text.trim();
    if (nombre.isEmpty ||
        nombre.length > 200 ||
        _contacto.text.length > 200 ||
        _observaciones.text.length > 2000 ||
        dias == null ||
        dias < 1 ||
        dias > 365 ||
        (dias > 7 && !_permiso('condiciones'))) {
      setState(() => _error =
          'Revise solicitante, contacto, observaciones y vigencia (1–365 días; más de 7 requiere permiso de condiciones).');
      return;
    }
    b
      ..nombreCliente = nombre
      ..contacto = _contacto.text
      ..observaciones = _observaciones.text
      ..venceUtc = dias != 7 ? DateTime.now().toUtc().add(Duration(days: dias)).toIso8601String() : null;
    Cotizacion? creada;
    final ok = await _tarea(() async {
      creada = await _ejecutar(_repo.crearCotizacion(b));
    }, sufijoError: ' Si se perdió la respuesta, consulte el listado antes de volver a emitir para evitar duplicados.');
    if (!ok || creada == null || !mounted) return;
    setState(() {
      _documento = creada;
      _borrador = null;
    });
    _ctrl.cotizacionEmitida(creada!);
    if (_permiso('consultar')) await _cargar();
  }

  Future<void> _duplicar() async {
    final c = _documento;
    if (c == null || _ocupado || !_permiso('crear') || !_permiso('consultar')) return;
    final ok = await confirmarDialogo(context,
        titulo: 'Duplicar cotización',
        mensaje:
            'Se emitirá una nueva cotización con precios e impuestos actuales y vigencia de siete días. No conserva descuentos especiales ni modifica la original.');
    if (!ok || !mounted) return;
    final bien = await _tarea(() async {
      _documento = await _ejecutar(_repo.duplicarCotizacion(c.id));
      _revision = null;
    });
    if (bien && mounted) await _cargar();
  }

  Future<void> _eliminarLinea(DisponibilidadCotizacion d) async {
    final c = _documento;
    if (c == null || _ocupado || !_permiso('editar') || d.hayInventarioDisponible) return;
    if (c.estadoVisible != 'Emitida') {
      setState(() => _error = 'Solo se pueden eliminar líneas de una cotización emitida.');
      return;
    }
    if (c.detalles.length <= 1) {
      setState(() => _error = 'La cotización debe conservar al menos una línea; use Anular.');
      return;
    }
    final linea = c.detalles.where((x) => x.renglon == d.renglon).firstOrNull;
    if (linea == null) {
      setState(() => _error = 'El renglón ya no existe en el documento.');
      return;
    }
    final ok = await confirmarDialogo(context,
        titulo: 'Eliminar línea',
        mensaje:
            'Se quitará de ${c.numero} el renglón ${d.renglon} (${linea.codigo} · ${linea.descripcion}) y se recalcularán los totales.',
        confirmar: 'Eliminar',
        advertencia: true);
    if (!ok || !mounted) return;
    final bien = await _tarea(() async {
      _documento = await _ejecutar(_repo.eliminarLineaCotizacion(c.id, d.renglon));
      _revision = await _ejecutar(_repo.recuperarCotizacion(c.id));
    });
    if (bien && mounted) await _cargar();
  }

  Future<void> _anular() async {
    final c = _documento;
    final motivo = _motivo.text.trim();
    if (c == null ||
        _ocupado ||
        !_permiso('anular') ||
        motivo.isEmpty ||
        motivo.length > 500 ||
        !['Emitida', 'Vencida'].contains(c.estadoVisible)) {
      return;
    }
    final ok = await confirmarDialogo(context,
        titulo: 'Anular cotización', mensaje: '¿Anular ${c.numero}? Motivo: $motivo');
    if (!ok || !mounted) return;
    final bien = await _tarea(() async {
      await _ejecutar(_repo.anularCotizacion(c.id, motivo));
      _documento = await _ejecutar(_repo.cotizacion(c.id));
      _revision = null;
    });
    if (bien && mounted) await _cargar();
  }

  Future<void> _eliminar() async {
    final c = _documento;
    if (c == null || _ocupado || !_permiso('eliminar')) return;
    if (!['Vencida', 'Anulada'].contains(c.estadoVisible)) {
      setState(() => _error = 'Solo se pueden eliminar cotizaciones vencidas o anuladas.');
      return;
    }
    final ok = await confirmarDialogo(context,
        titulo: 'Eliminar cotización',
        mensaje: 'Se eliminará definitivamente ${c.numero}. Esta acción no se puede deshacer.',
        confirmar: 'Eliminar',
        advertencia: true);
    if (!ok || !mounted) return;
    final bien = await _tarea(() async {
      await _ejecutar(_repo.eliminarCotizacion(c.id));
      _documento = null;
      _revision = null;
    });
    if (bien && mounted) await _cargar();
  }

  /// [pdf] true = guarda el PDF en Descargas y lo abre; false = diálogo de impresión de Windows.
  Future<void> _salidaDocumento(bool pdf) async {
    final c = _documento;
    if (c == null) return;
    final aviso = ref.read(avisoProvider.notifier);
    try {
      final ciudad = ref.read(posControllerProvider.notifier).configuracion?.municipio ?? '';
      final bytes = await CotizacionPdf.generar(c, ciudad: ciudad.isEmpty ? 'Tegucigalpa' : ciudad);
      if (pdf) {
        await guardarYAbrirPdf('Cotizacion-${c.numero}.pdf', bytes);
      } else {
        await Printing.layoutPdf(onLayout: (_) async => bytes, name: c.numero);
      }
    } catch (_) {
      aviso.error('No fue posible generar el documento de la cotización.');
    }
  }

  // ------------------------------------------------------------------- UI

  String get _titulo => _documento != null ? 'Detalle de cotización' : (_borrador != null ? 'Guardar cotización' : 'Cotizaciones');

  @override
  Widget build(BuildContext context) {
    final bloqueado = ref.watch(posControllerProvider.select((s) => s.cotizacionCargando));
    final puedeConsultar = ref.watch(authControllerProvider.select((a) => a.tiene('cotizaciones.consultar')));
    final enLista = _documento == null && _borrador == null;
    return AppDialog(
      titulo: _titulo,
      ancho: 1100,
      onCerrar: _ocupado ? null : () => Navigator.of(context).pop(),
      footer: Row(children: [
        if (_documento != null && puedeConsultar) ...[
          BtnSecundario('Volver al listado',
              icono: FontAwesomeIcons.arrowLeft, onPressed: _ocupado || bloqueado ? null : _volverListado),
          const SizedBox(width: 8),
        ],
        BtnSecundario('Cerrar', onPressed: _ocupado ? null : () => Navigator.of(context).pop()),
        const Spacer(),
        if (enLista && puedeConsultar) ...[
          Text('Página ${_pagina.currentPage} de ${_pagina.totalPages == 0 ? 1 : _pagina.totalPages} · ${_pagina.totalItems} documentos',
              style: const TextStyle(color: Tk.textoSuave, fontSize: 13)),
          const SizedBox(width: 8),
          BtnSecundario('Anterior', onPressed: _ocupado || _pagina.currentPage <= 1 ? null : () => _cargar(_pagina.currentPage - 1)),
          const SizedBox(width: 6),
          BtnSecundario('Siguiente',
              onPressed: _ocupado || _pagina.currentPage >= _pagina.totalPages ? null : () => _cargar(_pagina.currentPage + 1)),
        ],
      ]),
      child: AbsorbPointer(
        absorbing: bloqueado,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_error.isNotEmpty) _alerta(_error, const Color(0xFFFDECEA), const Color(0xFF7C1810), const Color(0xFFF3C1BB)),
          if (_ocupado || bloqueado) _alerta('Procesando…', const Color(0xFFE6F1FB), const Color(0xFF124C80), const Color(0xFFB9D6EF)),
          if (_documento == null && _borrador != null) _formGuardar(_borrador!),
          if (enLista && puedeConsultar) _listado(),
          if (enLista && !puedeConsultar)
            const Padding(padding: EdgeInsets.all(16), child: Text('No tienes permiso para consultar cotizaciones (cotizaciones.consultar).')),
          if (_documento != null) _detalle(_documento!),
        ]),
      ),
    );
  }

  Widget _alerta(String t, Color fondo, Color texto, Color borde) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: fondo, border: Border.all(color: borde), borderRadius: BorderRadius.circular(6)),
        child: Text(t, style: TextStyle(color: texto)),
      );

  Widget _celda(String t, {double? w, bool b = false, TextAlign a = TextAlign.left, Color? color}) {
    final x = Text(t,
        textAlign: a,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontWeight: b ? FontWeight.w700 : null, color: color));
    return w == null ? Expanded(child: x) : SizedBox(width: w, child: x);
  }

  Widget _campo(String etiqueta, TextEditingController c, {int? max, int lineas = 1, TextInputType? tipo, double? ancho}) {
    final w = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(etiqueta),
      const SizedBox(height: 4),
      TextField(
        controller: c,
        enabled: !_ocupado,
        maxLength: max,
        maxLines: lineas,
        keyboardType: tipo,
        decoration: const InputDecoration(counterText: ''),
      ),
    ]);
    return ancho == null ? Expanded(child: w) : SizedBox(width: ancho, child: w);
  }

  // ------------------------------------------------------- guardar cotización

  Widget _formGuardar(CrearCotizacion b) {
    final puedeCondiciones = _permiso('condiciones');
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(border: Border.all(color: Tk.bordeSuave), borderRadius: BorderRadius.circular(6)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Guardar cotización · ${b.detalles.length} líneas', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
        const SizedBox(height: 6),
        const Text('No reserva inventario ni registra pagos. Los importes definitivos los devuelve el documento guardado.'),
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _campo('Solicitante', _solicitante, max: 200),
          const SizedBox(width: 10),
          _campo('Contacto', _contacto, max: 200),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          _campo('Vigencia (días${puedeCondiciones ? ', 1–365' : ', máx. 7'})', _dias, max: 3, tipo: TextInputType.number, ancho: 220),
        ]),
        const SizedBox(height: 10),
        _campo('Observaciones', _observaciones, max: 2000, lineas: 3, ancho: null),
        const SizedBox(height: 12),
        Container(
          color: Tk.tablaHead,
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            _celda('Artículo', b: true),
            _celda('Cantidad', w: 90, b: true, a: TextAlign.right),
            _celda('Precio antes del descuento', w: 190, b: true, a: TextAlign.right),
            _celda('Precio después del descuento', w: 200, b: true, a: TextAlign.right),
          ]),
        ),
        for (var i = 0; i < b.detalles.length; i++)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Tk.bordeSuave))),
            child: Row(children: [
              _celda(i < widget.lineas.length
                  ? '${widget.lineas[i].codigo} · ${widget.lineas[i].descripcion}'
                  : '${b.detalles[i].articuloId}'),
              _celda(_num(b.detalles[i].cantidad), w: 90, a: TextAlign.right),
              _celda(formatoMiles(b.detalles[i].precioCompleto), w: 190, a: TextAlign.right),
              _celda(formatoMiles(b.detalles[i].precio), w: 200, a: TextAlign.right),
            ]),
          ),
        const SizedBox(height: 8),
        Text('Total estimado del carrito: ${formatoMiles(_totalEstimado)} HNL. Al guardar prevalecen los importes calculados y persistidos por el servidor.'),
        const SizedBox(height: 10),
        FilledButton(
          onPressed: _ocupado || !_permiso('crear') ? null : _guardar,
          child: const Text('Guardar cotización'),
        ),
      ]),
    );
  }

  String _num(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  // ----------------------------------------------------------------- listado

  Widget _listado() {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          flex: 3,
          child: SizedBox(
            height: 36,
            child: TextField(
              controller: _buscar,
              onSubmitted: (_) => _cargar(),
              decoration: InputDecoration(
                hintText: 'Número, ID, solicitante o contacto',
                prefixText: 'Buscar  ',
                suffixIcon: IconButton(
                    tooltip: 'Buscar',
                    icon: const FaIcon(FontAwesomeIcons.magnifyingGlass, size: 14),
                    onPressed: _ocupado ? null : _cargar),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 200,
          child: DropdownButtonFormField<String>(
            initialValue: _estado,
            isDense: true,
            decoration: const InputDecoration(prefixText: 'Estado  '),
            items: [
              const DropdownMenuItem(value: '', child: Text('Todos')),
              for (final e in estadosCotizacion) DropdownMenuItem(value: e, child: Text(e)),
            ],
            onChanged: (v) {
              _estado = v ?? '';
              _cargar();
            },
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 170,
          child: DropdownButtonFormField<int>(
            initialValue: _pageSize,
            isDense: true,
            decoration: const InputDecoration(prefixText: 'Por página  '),
            items: const [20, 50, 100].map((n) => DropdownMenuItem(value: n, child: Text('$n'))).toList(),
            onChanged: (v) {
              _pageSize = v ?? 20;
              _cargar();
            },
          ),
        ),
      ]),
      const SizedBox(height: 10),
      Container(
        color: Tk.tablaHead,
        padding: const EdgeInsets.all(8),
        child: Row(children: [
          _celda('Número', w: 130, b: true),
          _celda('Emisión', w: 160, b: true),
          _celda('Vencimiento', w: 160, b: true),
          _celda('Solicitante', b: true),
          _celda('Estado', w: 100, b: true),
          _celda('Total', w: 130, b: true, a: TextAlign.right),
          const SizedBox(width: 70),
        ]),
      ),
      if (_pagina.items.isEmpty && !_ocupado)
        const Padding(padding: EdgeInsets.all(20), child: Center(child: Text('Sin cotizaciones'))),
      for (final c in _pagina.items)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Tk.bordeSuave))),
          child: Row(children: [
            _celda(c.numero, w: 130),
            _celda(fechaCotizacion(c.fechaUtc), w: 160),
            _celda(fechaCotizacion(c.venceUtc), w: 160),
            _celda(c.nombreCliente),
            _celda(c.estadoEfectivo, w: 100),
            _celda('${c.moneda} ${formatoMiles(c.total)}', w: 130, a: TextAlign.right),
            SizedBox(
              width: 70,
              child: OutlinedButton(onPressed: _ocupado ? null : () => _ver(c.id), child: const Text('Ver')),
            ),
          ]),
        ),
    ]);
  }

  // ----------------------------------------------------------------- detalle

  Widget _kv(String k, String v) => SizedBox(
        width: 480,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(k, style: const TextStyle(fontSize: 12.8, color: Tk.textoSuave)),
            Text(v),
          ]),
        ),
      );

  Widget _detalle(Cotizacion c) {
    final estado = c.estadoVisible;
    final borde = Border.all(color: Tk.bordeSuave);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(8),
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(color: const Color(0xFFF8FAFC), border: borde, borderRadius: BorderRadius.circular(6)),
        child: Row(children: [
          Text('${c.numero} · ', style: const TextStyle(fontWeight: FontWeight.w600)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
                color: estado == 'Vencida' ? Tk.bootstrapDanger : const Color(0xFF667286), borderRadius: BorderRadius.circular(4)),
            child: Text(estado, style: const TextStyle(color: Colors.white, fontSize: 12)),
          ),
          const Spacer(),
          BtnSecundario('Imprimir', onPressed: _ocupado || !_permiso('consultar') ? null : () => _salidaDocumento(false)),
          const SizedBox(width: 6),
          BtnSecundario('PDF', onPressed: _ocupado || !_permiso('consultar') ? null : () => _salidaDocumento(true)),
        ]),
      ),
      Wrap(children: [
        _kv('Tienda', c.tienda),
        _kv('Dirección', c.direccion),
        _kv('Teléfono / correo', '${c.telefono} · ${c.correo}'),
        _kv('Solicitante / contacto', '${c.nombreCliente} · ${c.contacto}'),
        _kv('Emisión', fechaCotizacion(c.fechaUtc)),
        _kv('Vencimiento', fechaCotizacion(c.venceUtc)),
      ]),
      Text('Precios ${c.impuestoIncluidoEnPrecio ? 'con' : 'sin'} impuesto. Importes por línea con impuesto.',
          style: const TextStyle(fontSize: 12.8, color: Tk.textoSuave)),
      const SizedBox(height: 6),
      Container(
        color: Tk.tablaHead,
        padding: const EdgeInsets.all(8),
        child: Row(children: [
          _celda('Código', w: 130, b: true),
          _celda('Descripción', b: true),
          _celda('Cantidad', w: 90, b: true, a: TextAlign.right),
          _celda('Precio', w: 100, b: true, a: TextAlign.right),
          _celda('Descuento aplicado', w: 150, b: true, a: TextAlign.right),
          _celda('Importe', w: 110, b: true, a: TextAlign.right),
        ]),
      ),
      for (final d in c.detalles)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Tk.bordeSuave))),
          child: Row(children: [
            _celda(d.codigo, w: 130),
            _celda(d.descripcion),
            _celda(_num(d.cantidad), w: 90, a: TextAlign.right),
            _celda(formatoMiles(d.precio), w: 100, a: TextAlign.right),
            _celda(formatoMiles(d.descuento), w: 150, a: TextAlign.right),
            _celda(formatoMiles(d.total), w: 110, a: TextAlign.right),
          ]),
        ),
      const SizedBox(height: 10),
      Align(
        alignment: Alignment.centerRight,
        child: Container(
          width: 460,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: const Color(0xFFF8FAFC), border: borde, borderRadius: BorderRadius.circular(6)),
          child: Column(children: [
            _tot('Base después del descuento (sin impuesto)', formatoMiles(c.subtotal)),
            _tot('Descuento informativo (ya aplicado)', formatoMiles(c.descuento), suave: true),
            _tot('Impuestos', formatoMiles(c.impuestos)),
            const Divider(),
            _tot('Total ${c.moneda}', formatoMiles(c.total), fuerte: true),
          ]),
        ),
      ),
      const SizedBox(height: 10),
      if (c.observaciones.isNotEmpty) ...[
        const Text('Observaciones', style: TextStyle(fontWeight: FontWeight.w600)),
        Text(c.observaciones),
        const SizedBox(height: 6),
      ],
      if (c.condiciones.isNotEmpty) ...[
        const Text('Condiciones', style: TextStyle(fontWeight: FontWeight.w600)),
        Text(c.condiciones),
        const SizedBox(height: 6),
      ],
      const Text('Válida hasta el vencimiento indicado. Sujeta a disponibilidad. No acredita pago.',
          style: TextStyle(fontSize: 12.8, color: Tk.textoSuave)),
      if ((c.motivoAnulacion ?? '').isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('Motivo de anulación: ${c.motivoAnulacion}', style: const TextStyle(color: Tk.bootstrapDanger)),
        ),
      const Divider(height: 24),
      Wrap(spacing: 8, runSpacing: 8, children: [
        OutlinedButton(
          onPressed: _ocupado || !_permiso('consultar') || estado == 'Convertida' ? null : _recuperar,
          child: const Text('Actualizar disponibilidad'),
        ),
        if (_permiso('crear') && _permiso('consultar'))
          BtnSecundario('Duplicar con precios actuales', onPressed: _ocupado ? null : _duplicar),
        if (_permiso('eliminar') && ['Vencida', 'Anulada'].contains(estado))
          OutlinedButton(
            onPressed: _ocupado ? null : _eliminar,
            style: OutlinedButton.styleFrom(foregroundColor: Tk.bootstrapDanger, side: const BorderSide(color: Tk.bootstrapDanger)),
            child: const Text('Eliminar'),
          ),
      ]),
      if (_revision != null) _disponibilidad(_revision!, c),
      if (_permiso('anular') && (estado == 'Emitida' || estado == 'Vencida')) ...[
        const Divider(height: 24),
        const Text('Motivo de anulación', style: TextStyle(fontSize: 12.8, color: Tk.textoSuave)),
        const SizedBox(height: 4),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: TextField(
              controller: _motivo,
              maxLength: 500,
              maxLines: 2,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(counterText: ''),
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: _ocupado || _motivo.text.trim().isEmpty ? null : _anular,
            style: OutlinedButton.styleFrom(foregroundColor: Tk.bootstrapDanger, side: const BorderSide(color: Tk.bootstrapDanger)),
            child: const Text('Anular'),
          ),
        ]),
      ],
    ]);
  }

  Widget _tot(String k, String v, {bool suave = false, bool fuerte = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(
              child: Text(k,
                  style: TextStyle(fontSize: suave ? 12.8 : null, color: suave ? Tk.textoSuave : null, fontWeight: fuerte ? FontWeight.w600 : null))),
          Text(v, style: TextStyle(fontWeight: fuerte ? FontWeight.w600 : null)),
        ]),
      );

  Widget _disponibilidad(CotizacionRecuperada r, Cotizacion c) {
    final ok = r.puedeConvertirse;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: ok ? const Color(0xFFE6F4EC) : const Color(0xFFFDF3DC),
          border: Border.all(color: ok ? const Color(0xFFB7DEC8) : const Color(0xFFEBD08A)),
          borderRadius: BorderRadius.circular(6),
        ),
        child: DefaultTextStyle.merge(
          style: TextStyle(fontSize: 13, color: ok ? const Color(0xFF12512F) : const Color(0xFF6B4800)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              'Estado: ${r.estadoEfectivo} · ${ok ? 'Disponible para conversión; se revalidará al cobrar' : 'Cobro bloqueado por vigencia o disponibilidad'}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            Text('Consulta: ${fechaCotizacion(r.inventarioConsultadoUtc)}'),
            Text(r.resumenDisponibilidad),
          ]),
        ),
      ),
      const SizedBox(height: 6),
      const Text('Solicitado y faltante son totales por artículo, repetidos en sus renglones; no se suman nuevamente.',
          style: TextStyle(fontSize: 12.8, color: Tk.textoSuave)),
      const SizedBox(height: 6),
      Container(
        color: Tk.tablaHead,
        padding: const EdgeInsets.all(8),
        child: Row(children: [
          _celda('Renglón', w: 70, b: true, a: TextAlign.right),
          _celda('Código', w: 120, b: true),
          _celda('Descripción', b: true),
          _celda('Solicitado', w: 90, b: true, a: TextAlign.right),
          _celda('Disponible', w: 90, b: true, a: TextAlign.right),
          _celda('Faltante', w: 80, b: true, a: TextAlign.right),
          _celda('Situación', w: 200, b: true),
          const SizedBox(width: 50),
        ]),
      ),
      for (final d in r.disponibilidad)
        Builder(builder: (_) {
          final linea = c.detalles.where((x) => x.renglon == d.renglon).firstOrNull;
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: d.hayInventarioDisponible ? null : const Color(0xFFFDECEA),
              border: const Border(bottom: BorderSide(color: Tk.bordeSuave)),
            ),
            child: Row(children: [
              _celda('${d.renglon}', w: 70, a: TextAlign.right),
              _celda(linea?.codigo ?? '${d.articuloId}', w: 120),
              _celda(linea?.descripcion ?? ''),
              _celda(_num(d.cantidadSolicitadaArticulo), w: 90, a: TextAlign.right),
              _celda(_num(d.cantidadDisponible), w: 90, a: TextAlign.right),
              _celda(_num(d.cantidadFaltante), w: 80, a: TextAlign.right),
              _celda('${d.hayInventarioDisponible ? 'Disponible' : (d.motivo ?? '')}${d.requiereSerie ? ' · Elegir series al vender' : ''}', w: 200),
              SizedBox(
                width: 50,
                child: !d.hayInventarioDisponible && _permiso('editar')
                    ? IconButton(
                        tooltip: 'Eliminar línea de la cotización',
                        icon: const FaIcon(FontAwesomeIcons.trash, size: 14, color: Tk.bootstrapDanger),
                        onPressed: _ocupado ? null : () => _eliminarLinea(d),
                      )
                    : null,
              ),
            ]),
          );
        }),
      const SizedBox(height: 10),
      if (_permiso('convertir'))
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            onPressed: _ocupado ? null : _cargarPos,
            child: const Text('Cargar en POS para revisión'),
          ),
        ),
    ]);
  }
}
