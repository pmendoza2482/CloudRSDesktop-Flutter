import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/avisos_host.dart';
import 'package:cloudrs_core/utils/money.dart';
import 'package:cloudrs_core/auth/auth_controller.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import '../../application/pedidos_web_logic.dart';
import '../../application/pos_controller.dart';
import '../../data/pedidos_web_models.dart';
import '../../data/pos_repository.dart';
import 'package:cloudrs_core/ui/dialogo.dart';

/// F8 "Pedidos Web": listado con filtros y paginación.
Future<void> mostrarPedidosWeb(BuildContext context) =>
    showDialog<void>(context: context, barrierDismissible: false, builder: (_) => const _PedidosWebDialog());

// ---------------------------------------------------------------------------
// Utilidades de presentación
// ---------------------------------------------------------------------------

Widget _badgeEstado(int estado) {
  final (fondo, texto) = EstadoPedido.colores(estado);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(4)),
    child: Text(EstadoPedido.texto(estado), style: TextStyle(color: texto, fontSize: 12, fontWeight: FontWeight.w600)),
  );
}

Widget _celda(String t, {double? w, bool b = false, TextAlign a = TextAlign.left}) {
  final x = Text(t, textAlign: a, overflow: TextOverflow.ellipsis, style: b ? const TextStyle(fontWeight: FontWeight.w700) : null);
  return w == null ? Expanded(child: x) : SizedBox(width: w, child: x);
}

Widget _alerta(String t, {bool error = true}) => Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: error ? const Color(0xFFFDECEA) : const Color(0xFFFDF3DC),
        border: Border.all(color: error ? const Color(0xFFF3C1BB) : const Color(0xFFEBD08A)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(t, style: TextStyle(color: error ? const Color(0xFF7C1810) : const Color(0xFF6B4800))),
    );

Widget _caja(String titulo, Widget hijo) => Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: Tk.bordeSuave), borderRadius: BorderRadius.circular(6)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        hijo,
      ]),
    );

Widget _kv(String k, Widget v, {double kw = 130}) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: kw, child: Text(k, style: const TextStyle(fontSize: 13, color: Tk.textoSuave))),
        Expanded(child: v),
      ]),
    );

Widget _txt(String t, {bool b = false}) =>
    Text(t, style: TextStyle(fontSize: 13, fontWeight: b ? FontWeight.w600 : null));

String _hnl(num v) => formatoMoneda(v);

// ---------------------------------------------------------------------------
// Listado
// ---------------------------------------------------------------------------

class _PedidosWebDialog extends ConsumerStatefulWidget {
  const _PedidosWebDialog();

  @override
  ConsumerState<_PedidosWebDialog> createState() => _PedidosWebDialogState();
}

class _PedidosWebDialogState extends ConsumerState<_PedidosWebDialog> {
  PosRepository get _repo => ref.read(posRepositoryProvider);
  AvisoNotifier get _aviso => ref.read(avisoProvider.notifier);
  static final _fmtFecha = DateFormat('yyyy-MM-dd');

  final _numero = TextEditingController();
  final _cliente = TextEditingController();
  final _telefono = TextEditingController();
  final _email = TextEditingController();
  int? _estado;
  late DateTime _desde, _hasta;
  int _page = 1, _size = 20, _total = 0;
  List<PedidoResumen> _items = const [];
  bool _cargando = false;
  int? _cargandoDetalleId;

  static const _estados = <(int?, String)>[
    (null, 'Todos'),
    (EstadoPedido.pendiente, 'Pendiente'),
    (EstadoPedido.preparando, 'Preparando'),
    (EstadoPedido.listaParaRecoger, 'Lista para recoger'),
    (EstadoPedido.entregada, 'Entregada'),
    (EstadoPedido.cancelada, 'Cancelada'),
    (EstadoPedido.expirada, 'Expirada'),
  ];

  int get _totalPages => _size > 0 ? ((_total / _size).ceil()).clamp(1, 1 << 30) : 1;

  @override
  void initState() {
    super.initState();
    _reiniciarFechas();
    _buscar();
  }

  void _reiniciarFechas() {
    final hoy = DateTime.now();
    _desde = hoy.subtract(const Duration(days: 15));
    _hasta = hoy.add(const Duration(days: 1));
  }

  @override
  void dispose() {
    for (final c in [_numero, _cliente, _telefono, _email]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _buscar({bool reiniciar = true}) async {
    if (_cargando) return;
    if (reiniciar) _page = 1;
    setState(() => _cargando = true);
    try {
      final r = await _repo.buscarPedidosWeb({
        'numeroOrden': _numero.text.trim(),
        'nombreCliente': _cliente.text.trim(),
        'telefono': _telefono.text.trim(),
        'email': _email.text.trim(),
        'estado': _estado,
        'fechaDesde': _fmtFecha.format(_desde),
        'fechaHasta': _fmtFecha.format(_hasta),
        'pageNumber': _page,
        'pageSize': _size,
      });
      if (!mounted) return;
      if (!r.success) {
        _items = const [];
        _total = 0;
        _aviso.error(r.message ?? 'No fue posible buscar los pedidos web.');
      } else {
        _items = r.data?.items ?? const [];
        _total = r.data?.totalRecords ?? 0;
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      _items = const [];
      _total = 0;
      _aviso.error(e.message);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  void _limpiar() {
    _numero.clear();
    _cliente.clear();
    _telefono.clear();
    _email.clear();
    _estado = null;
    _reiniciarFechas();
    _size = 20;
    _page = 1;
    _buscar(reiniciar: false);
  }

  Future<void> _ver(PedidoResumen o) async {
    if (_cargandoDetalleId != null) return;
    setState(() => _cargandoDetalleId = o.id);
    PedidoDetalle? detalle;
    try {
      final r = await _repo.detallePedidoWeb(o.id);
      if (!r.success || r.data == null) {
        _aviso.error(r.message ?? 'No fue posible obtener el detalle del pedido.');
      } else {
        detalle = r.data;
      }
    } on ApiException catch (e) {
      _aviso.error(e.message);
    } finally {
      if (mounted) setState(() => _cargandoDetalleId = null);
    }
    if (detalle == null || !mounted) return;
    final cambio = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DetallePedidoDialog(detalle: detalle!),
    );
    if (cambio == true && mounted) await _buscar(reiniciar: false);
  }

  Future<void> _elegirFecha(bool inicio) async {
    final d = await showDatePicker(
      context: context,
      initialDate: inicio ? _desde : _hasta,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => inicio ? _desde = d : _hasta = d);
  }

  Widget _campo(String etiqueta, Widget c, {int flex = 1}) => Expanded(
        flex: flex,
        child: Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(etiqueta, style: const TextStyle(fontSize: 12.8)),
            const SizedBox(height: 2),
            SizedBox(height: 34, child: c),
          ]),
        ),
      );

  Widget _txtField(TextEditingController c) =>
      TextField(controller: c, onSubmitted: (_) => _buscar(), decoration: const InputDecoration(isDense: true));

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      titulo: 'Pedidos Web',
      ancho: 1150,
      onCerrar: () => Navigator.of(context).pop(),
      footer: Row(children: [
        Text('Página $_page de $_totalPages', style: const TextStyle(fontSize: 13)),
        const SizedBox(width: 8),
        Text('(Total: $_total)', style: const TextStyle(fontSize: 13, color: Tk.textoSuave)),
        const SizedBox(width: 8),
        SizedBox(
          width: 90,
          child: DropdownButtonFormField<int>(
            initialValue: _size,
            isDense: true,
            items: const [20, 50, 100].map((n) => DropdownMenuItem(value: n, child: Text('$n'))).toList(),
            onChanged: _cargando
                ? null
                : (v) {
                    _size = v ?? 20;
                    _page = 1;
                    _buscar(reiniciar: false);
                  },
          ),
        ),
        const Spacer(),
        BtnSecundario('Anterior',
            onPressed: _page <= 1 || _cargando
                ? null
                : () {
                    _page--;
                    _buscar(reiniciar: false);
                  }),
        const SizedBox(width: 6),
        BtnSecundario('Siguiente',
            onPressed: _page >= _totalPages || _cargando
                ? null
                : () {
                    _page++;
                    _buscar(reiniciar: false);
                  }),
      ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          _campo('Número Orden', _txtField(_numero)),
          _campo('Nombre Cliente', _txtField(_cliente)),
          _campo('Teléfono', _txtField(_telefono)),
          _campo('Email', _txtField(_email)),
        ]),
        const SizedBox(height: 8),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          _campo(
            'Estado',
            DropdownButtonFormField<int?>(
              initialValue: _estado,
              isDense: true,
              items: [for (final e in _estados) DropdownMenuItem<int?>(value: e.$1, child: Text(e.$2))],
              onChanged: (v) => setState(() => _estado = v),
            ),
          ),
          _campo('Fecha Desde', OutlinedButton(onPressed: () => _elegirFecha(true), child: Text(_fmtFecha.format(_desde)))),
          _campo('Fecha Hasta', OutlinedButton(onPressed: () => _elegirFecha(false), child: Text(_fmtFecha.format(_hasta)))),
          Expanded(
            child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              BtnSecundario('Limpiar', onPressed: _cargando ? null : _limpiar),
              const SizedBox(width: 8),
              FilledButton(onPressed: _cargando ? null : _buscar, child: const Text('Buscar')),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        Container(
          color: Tk.tablaHead,
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            _celda('Número Orden', w: 130, b: true),
            _celda('Fecha', w: 130, b: true),
            _celda('Cliente', b: true),
            _celda('Teléfono', w: 100, b: true),
            _celda('Forma Pago', w: 100, b: true),
            _celda('Método Entrega', w: 130, b: true),
            _celda('Total', w: 110, b: true, a: TextAlign.right),
            _celda('Estado', w: 130, b: true),
            const SizedBox(width: 80),
          ]),
        ),
        if (_cargando)
          const Padding(padding: EdgeInsets.all(20), child: Center(child: Text('Cargando pedidos web...'))),
        for (final o in _items)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Tk.bordeSuave))),
            child: Row(children: [
              _celda(o.numeroOrden, w: 130),
              _celda(fechaPedido(o.fechaCreacion), w: 130),
              _celda(o.nombreCliente),
              _celda(o.telefono, w: 100),
              _celda(FormaPagoPedido.texto(o.formaPago), w: 100),
              _celda(MetodoEntregaPedido.texto(o.metodoEntrega), w: 130),
              _celda(_hnl(o.total), w: 110, a: TextAlign.right),
              SizedBox(width: 130, child: Align(alignment: Alignment.centerLeft, child: _badgeEstado(o.estado))),
              SizedBox(
                width: 80,
                child: EstadoPedido.permitidos(o.estado).isNotEmpty
                    ? OutlinedButton(
                        onPressed: _cargandoDetalleId != null ? null : () => _ver(o),
                        child: Text(_cargandoDetalleId == o.id ? '...' : 'Ver'),
                      )
                    : const Text('Finalizada', style: TextStyle(color: Tk.textoSuave, fontSize: 12.8)),
              ),
            ]),
          ),
        if (!_cargando && _items.isEmpty)
          const Padding(padding: EdgeInsets.all(20), child: Center(child: Text('No hay pedidos web para mostrar'))),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Detalle + procesar venta
// ---------------------------------------------------------------------------

class _DetallePedidoDialog extends ConsumerStatefulWidget {
  const _DetallePedidoDialog({required this.detalle});
  final PedidoDetalle detalle;

  @override
  ConsumerState<_DetallePedidoDialog> createState() => _DetallePedidoDialogState();
}

class _DetallePedidoDialogState extends ConsumerState<_DetallePedidoDialog> {
  PosRepository get _repo => ref.read(posRepositoryProvider);
  AvisoNotifier get _aviso => ref.read(avisoProvider.notifier);
  late final PedidosWebLogic _logic = PedidosWebLogic(_repo);

  late PedidoDetalle _d = widget.detalle;
  bool _procesando = false, _verificando = false, _cambioRealizado = false;
  List<LineaSeriesPedido> _lineasSeries = [];
  List<Map<String, dynamic>>? _seriesEnvio;
  bool _comprobanteFallo = false;

  void _cerrar() {
    if (_procesando) return;
    Navigator.of(context).pop(_cambioRealizado);
  }

  Future<void> _procesarVenta() async {
    if (_procesando || _verificando) return;
    setState(() => _verificando = true);
    EstadoSeriesPedido estado;
    try {
      estado = await _logic.verificarSeries(_d.detalles);
    } finally {
      if (mounted) setState(() => _verificando = false);
    }
    if (!mounted) return;
    switch (estado) {
      case EstadoSeriesPedido.indeterminada:
        _aviso.error('No fue posible verificar si el pedido contiene unidades serializadas.');
      case EstadoSeriesPedido.serializada:
        await _abrirSeries();
      case EstadoSeriesPedido.ordinaria:
        _seriesEnvio = null;
        await _continuar();
    }
  }

  /// `abrirSeriesPedidoWeb`: recarga el detalle (debe seguir pendiente) y pide las series.
  Future<void> _abrirSeries() async {
    setState(() => _verificando = true);
    List<LineaSeriesPedido>? lineas;
    try {
      final r = await _repo.detallePedidoWeb(_d.id);
      if (!r.success || r.data == null) {
        _aviso.error(r.message ?? 'No fue posible obtener el detalle actualizado del pedido.');
        return;
      }
      _d = r.data!;
      _comprobanteFallo = false;
      if (_d.estado != EstadoPedido.pendiente) {
        _aviso.advertencia('El pedido ya no está pendiente; no se puede procesar la venta.');
        _cambioRealizado = true;
        return;
      }
      lineas = await _logic.lineasSerializadas(_d.detalles);
      if (lineas == null) {
        _aviso.error('No fue posible verificar si el pedido contiene unidades serializadas.');
        return;
      }
    } on ApiException catch (e) {
      _aviso.error(e.message);
      return;
    } finally {
      if (mounted) setState(() => _verificando = false);
    }
    if (!mounted) return;
    if (lineas.isEmpty) {
      _seriesEnvio = null;
      await _continuar();
      return;
    }
    _lineasSeries = lineas;
    await _pedirSeries();
  }

  Future<void> _pedirSeries({String error = ''}) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _SeriesPedidoDialog(pedidoId: _d.id, lineas: _lineasSeries, errorInicial: error),
    );
    if (ok != true || !mounted) {
      if (ok != true) {
        _seriesEnvio = null;
        _lineasSeries = [];
      }
      return;
    }
    _seriesEnvio = PedidosWebLogic.seriesParaEnvio(_lineasSeries);
    await _continuar();
  }

  Future<void> _continuar() async {
    if (_procesando || !mounted) return;
    final fp = _d.formaPago;
    if (![FormaPagoPedido.efectivo, FormaPagoPedido.transferencia, FormaPagoPedido.visa].contains(fp)) {
      _aviso.advertencia('Esta forma de pago aún no está disponible para procesar venta.');
      return;
    }
    final visa = fp == FormaPagoPedido.visa;
    final ok = await confirmarDialogo(
      context,
      titulo: visa ? 'Procesar venta pagada online' : 'Procesar venta',
      mensaje: visa
          ? 'Este pedido ya fue pagado mediante Visa/TodoPago. Al continuar se registrará la venta en el POS sin realizar un nuevo cobro a la tarjeta. ¿Desea continuar?'
          : (fp == FormaPagoPedido.efectivo
              ? 'Al continuar se abrirá el cobro en efectivo para ingresar el monto recibido. ¿Desea continuar?'
              : '¿Desea procesar esta venta con la forma de pago Transferencia?'),
      confirmar: 'Procesar Venta',
    );
    if (!ok || !mounted) return;
    var monto = 0.0;
    if (fp == FormaPagoPedido.efectivo) {
      final m = await showDialog<double>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _CobroEfectivoPedidoDialog(total: _d.total),
      );
      if (m == null || !mounted) return;
      monto = m;
    }
    await _ejecutar(monto);
  }

  Future<void> _ejecutar(double monto) async {
    final usuario = ref.read(authControllerProvider).usuario;
    final loteId = ref.read(posControllerProvider).loteId;
    if (usuario == null || usuario.id == 0 || loteId == 0 || usuario.login.trim().isEmpty) {
      _aviso.error('No existe información suficiente para procesar la venta.');
      return;
    }
    setState(() => _procesando = true);
    final r = await _logic.procesarVenta(
      pedido: _d,
      montoRecibido: monto,
      usuarioId: usuario.id,
      loteId: loteId,
      login: usuario.login.trim(),
      series: _seriesEnvio,
    );
    if (!mounted) return;
    setState(() => _procesando = false);
    if (r.exito) {
      _aviso.exito(r.mensaje);
      Navigator.of(context).pop(true);
      return;
    }
    _aviso.error(r.mensaje);
    if (r.cerrar) {
      Navigator.of(context).pop(true);
      return;
    }
    if (r.refrescarDetalle) {
      _cambioRealizado = true;
      await _refrescarTrasError();
    }
    if (r.reabrirSeries && _lineasSeries.isNotEmpty && mounted) {
      await _pedirSeries(error: r.mensaje);
    }
  }

  Future<void> _refrescarTrasError() async {
    try {
      final r = await _repo.detallePedidoWeb(_d.id);
      if (!r.success || r.data == null) {
        _aviso.advertencia('No fue posible consultar el estado del pedido. El procesamiento continúa sin confirmar.');
        return;
      }
      if (mounted) setState(() => _d = r.data!);
    } on ApiException {
      _aviso.advertencia('No fue posible consultar el estado del pedido. El procesamiento continúa sin confirmar.');
    }
  }

  Future<void> _cambiarEstado() async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CambiarEstadoDialog(pedido: _d),
    );
    if (ok == true && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    return AppDialog(
      titulo: 'Detalle Pedido Web',
      ancho: 1100,
      onCerrar: _procesando ? null : _cerrar,
      footer: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        BtnSecundario('Cerrar', onPressed: _procesando ? null : _cerrar),
        const SizedBox(width: 8),
        OutlinedButton(
          onPressed: _procesando || _verificando ? null : _procesarVenta,
          child: Text(_procesando ? 'Procesando venta...' : (_verificando ? 'Verificando...' : 'Procesar Venta')),
        ),
        if (d.cambiaEstado) ...[
          const SizedBox(width: 8),
          FilledButton(onPressed: _procesando ? null : _cambiarEstado, child: const Text('Cambiar Estado')),
        ],
      ]),
      child: AbsorbPointer(
        absorbing: _procesando,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: _caja(
                'Datos Generales',
                Column(children: [
                  _kv('Número Orden', _txt(d.numeroOrden, b: true)),
                  _kv('Estado', Align(alignment: Alignment.centerLeft, child: _badgeEstado(d.estado))),
                  _kv('Fecha Creación', _txt(fechaPedido(d.fechaCreacion))),
                  _kv('Fecha Expiración', _txt(fechaPedido(d.fechaExpiracion))),
                  _kv('Forma Pago',
                      _txt(d.formaPago == FormaPagoPedido.visa ? 'Tarjeta — TodoPago' : FormaPagoPedido.texto(d.formaPago))),
                  _kv('Método Entrega', _txt(MetodoEntregaPedido.texto(d.metodoEntrega))),
                ]),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _caja(
                'Cliente',
                Column(children: [
                  _kv('Nombre', _txt(d.nombreCliente, b: true), kw: 90),
                  _kv('Correo', _txt((d.email ?? '').isEmpty ? '---' : d.email!), kw: 90),
                  _kv('Teléfono', _txt(d.telefono), kw: 90),
                  if ((d.comentarios ?? '').isNotEmpty) _kv('Comentarios', _txt(d.comentarios!), kw: 90),
                ]),
              ),
            ),
          ]),
          if (d.metodoEntrega == MetodoEntregaPedido.recogerEnTienda ||
              (d.metodoEntrega == MetodoEntregaPedido.entregaADomicilio && d.direccion != null)) ...[
            const SizedBox(height: 12),
            _caja(
              'Dirección',
              d.metodoEntrega == MetodoEntregaPedido.recogerEnTienda
                  ? _txt('Recoger en tienda')
                  : Column(children: [
                      _kv('Nombre Contacto', _txt(d.direccion!.nombreContacto ?? '---')),
                      _kv('Teléfono', _txt(d.direccion!.telefono ?? '---')),
                      _kv('Departamento', _txt(d.direccion!.departamento ?? '---')),
                      _kv('Municipio', _txt(d.direccion!.municipio ?? '---')),
                      _kv('Dirección', _txt(d.direccion!.direccion ?? '---')),
                      _kv('Referencia', _txt(d.direccion!.referencia ?? '---')),
                    ]),
            ),
          ],
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 2, child: _productos(d)),
            const SizedBox(width: 12),
            Expanded(child: _totales(d)),
          ]),
          const SizedBox(height: 12),
          _caja('Pagos', _pagos(d)),
          if (d.formaPago == FormaPagoPedido.transferencia) ...[
            const SizedBox(height: 12),
            _caja('Comprobante de transferencia', _comprobante(d)),
          ],
        ]),
      ),
    );
  }

  Widget _productos(PedidoDetalle d) => _caja(
        'Productos',
        Column(children: [
          Container(
            color: Tk.tablaHead,
            padding: const EdgeInsets.all(6),
            child: Row(children: [
              _celda('Descripción', b: true),
              _celda('Cantidad', w: 70, b: true, a: TextAlign.right),
              _celda('Precio', w: 90, b: true, a: TextAlign.right),
              _celda('Impuesto', w: 90, b: true, a: TextAlign.right),
              _celda('Total', w: 100, b: true, a: TextAlign.right),
            ]),
          ),
          if (d.detalles.isEmpty) const Padding(padding: EdgeInsets.all(10), child: Text('Sin productos')),
          for (final p in d.detalles)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Tk.bordeSuave))),
              child: Row(children: [
                _celda(p.descripcionArticulo),
                _celda(p.cantidad == p.cantidad.roundToDouble() ? p.cantidad.toStringAsFixed(0) : '${p.cantidad}',
                    w: 70, a: TextAlign.right),
                _celda(_hnl(p.precio), w: 90, a: TextAlign.right),
                _celda(_hnl(p.impuesto), w: 90, a: TextAlign.right),
                _celda(_hnl(p.total), w: 100, a: TextAlign.right),
              ]),
            ),
        ]),
      );

  Widget _totales(PedidoDetalle d) {
    Widget fila(String k, num v, {bool grande = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            Expanded(child: Text(k, style: TextStyle(fontSize: grande ? 18 : null))),
            Text(_hnl(v), style: TextStyle(fontWeight: FontWeight.w700, fontSize: grande ? 18 : null)),
          ]),
        );
    return _caja(
      'Totales',
      Column(children: [
        fila('Subtotal', d.subTotal),
        fila('Envío', d.costoEnvio),
        fila('Impuesto', d.impuesto),
        const Divider(),
        fila('Total', d.total, grande: true),
      ]),
    );
  }

  Widget _pagos(PedidoDetalle d) {
    if (d.pagos.isEmpty) return const Text('Sin pagos registrados', style: TextStyle(color: Tk.textoSuave, fontSize: 13));
    return Column(children: [
      Container(
        color: Tk.tablaHead,
        padding: const EdgeInsets.all(6),
        child: Row(children: [
          _celda('Proveedor', b: true),
          _celda('Monto', w: 110, b: true, a: TextAlign.right),
          _celda('Estado', w: 130, b: true),
          _celda('Fecha', w: 130, b: true),
        ]),
      ),
      for (final p in d.pagos)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Row(children: [
            _celda(p.proveedor),
            _celda(_hnl(p.monto), w: 110, a: TextAlign.right),
            _celda(p.estado, w: 130),
            _celda(fechaPedido(p.fecha), w: 130),
          ]),
        ),
    ]);
  }

  Widget _comprobante(PedidoDetalle d) {
    final url = d.comprobanteUrl;
    if (url == null || url.isEmpty) {
      return const Text('El cliente no adjuntó comprobante.', style: TextStyle(color: Tk.textoSuave, fontSize: 13));
    }
    final enlace = TextButton(
      onPressed: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
      child: const Text('Ver imagen completa'),
    );
    if (_comprobanteFallo) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('No se pudo cargar el comprobante.', style: TextStyle(color: Tk.textoSuave, fontSize: 13)),
        enlace,
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        constraints: const BoxConstraints(maxWidth: 150, maxHeight: 150),
        decoration: BoxDecoration(border: Border.all(color: Tk.bordeSuave), borderRadius: BorderRadius.circular(4)),
        padding: const EdgeInsets.all(4),
        child: Image.network(url, fit: BoxFit.contain, errorBuilder: (_, e, s) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && !_comprobanteFallo) setState(() => _comprobanteFallo = true);
          });
          return const SizedBox(height: 40);
        }),
      ),
      enlace,
    ]);
  }
}

// ---------------------------------------------------------------------------
// Cobro en efectivo
// ---------------------------------------------------------------------------

class _CobroEfectivoPedidoDialog extends StatefulWidget {
  const _CobroEfectivoPedidoDialog({required this.total});
  final double total;

  @override
  State<_CobroEfectivoPedidoDialog> createState() => _CobroEfectivoPedidoDialogState();
}

class _CobroEfectivoPedidoDialogState extends State<_CobroEfectivoPedidoDialog> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double get _recibido => double.tryParse(_c.text.trim()) ?? 0;
  bool get _valido => PedidosWebLogic.efectivoValido(widget.total, _recibido);

  void _confirmar() {
    if (_valido) Navigator.of(context).pop(round2(_recibido));
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      titulo: 'Cobro en efectivo',
      ancho: 440,
      footer: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        BtnSecundario('Cancelar', onPressed: () => Navigator.of(context).pop()),
        const SizedBox(width: 8),
        FilledButton(onPressed: _valido ? _confirmar : null, child: const Text('Confirmar')),
      ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Total de la venta', style: TextStyle(fontSize: 13, color: Tk.textoSuave)),
        Text(_hnl(widget.total), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
        const SizedBox(height: 14),
        const Text('Monto recibido'),
        const SizedBox(height: 4),
        TextField(
          controller: _c,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _confirmar(),
        ),
        const SizedBox(height: 14),
        const Text('Cambio', style: TextStyle(fontSize: 13, color: Tk.textoSuave)),
        Text(_hnl(PedidosWebLogic.cambioEfectivo(widget.total, _recibido)),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Cambiar estado
// ---------------------------------------------------------------------------

class _CambiarEstadoDialog extends ConsumerStatefulWidget {
  const _CambiarEstadoDialog({required this.pedido});
  final PedidoDetalle pedido;

  @override
  ConsumerState<_CambiarEstadoDialog> createState() => _CambiarEstadoDialogState();
}

class _CambiarEstadoDialogState extends ConsumerState<_CambiarEstadoDialog> {
  late final List<int> _opciones = EstadoPedido.permitidos(widget.pedido.estado);
  late int? _nuevo = _opciones.isEmpty ? null : _opciones.first;
  bool _guardando = false;

  Future<void> _guardar() async {
    final n = _nuevo;
    if (n == null || _guardando) return;
    setState(() => _guardando = true);
    final aviso = ref.read(avisoProvider.notifier);
    try {
      final r = await ref.read(posRepositoryProvider).cambiarEstadoPedidoWeb(widget.pedido.id, n);
      if (!mounted) return;
      if (!r.success) {
        aviso.error(r.message ?? 'No fue posible actualizar el estado.');
        return;
      }
      aviso.exito(r.message ?? 'Estado actualizado correctamente');
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      aviso.error(e.message);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      titulo: 'Cambiar Estado',
      ancho: 440,
      onCerrar: _guardando ? null : () => Navigator.of(context).pop(),
      footer: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        BtnSecundario('Cancelar', onPressed: _guardando ? null : () => Navigator.of(context).pop()),
        const SizedBox(width: 8),
        FilledButton(onPressed: _guardando || _nuevo == null ? null : _guardar, child: Text(_guardando ? 'Guardando...' : 'Guardar')),
      ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(TextSpan(children: [
          const TextSpan(text: 'Orden '),
          TextSpan(text: widget.pedido.numeroOrden, style: const TextStyle(fontWeight: FontWeight.w700)),
        ])),
        const SizedBox(height: 6),
        Text.rich(TextSpan(children: [
          const TextSpan(text: 'Estado actual: '),
          TextSpan(text: EstadoPedido.texto(widget.pedido.estado), style: const TextStyle(fontWeight: FontWeight.w700)),
        ])),
        const SizedBox(height: 14),
        const Text('Nuevo Estado'),
        const SizedBox(height: 4),
        DropdownButtonFormField<int>(
          initialValue: _nuevo,
          items: [for (final o in _opciones) DropdownMenuItem(value: o, child: Text(EstadoPedido.texto(o)))],
          onChanged: _guardando ? null : (v) => setState(() => _nuevo = v),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Series del pedido
// ---------------------------------------------------------------------------

class _SeriesPedidoDialog extends ConsumerStatefulWidget {
  const _SeriesPedidoDialog({required this.pedidoId, required this.lineas, this.errorInicial = ''});
  final int pedidoId;
  final List<LineaSeriesPedido> lineas;
  final String errorInicial;

  @override
  ConsumerState<_SeriesPedidoDialog> createState() => _SeriesPedidoDialogState();
}

class _SeriesPedidoDialogState extends ConsumerState<_SeriesPedidoDialog> {
  PosRepository get _repo => ref.read(posRepositoryProvider);
  late String _error = widget.errorInicial;
  final _inputs = <LineaSeriesPedido, TextEditingController>{};
  final _agregando = <LineaSeriesPedido>{};

  @override
  void initState() {
    super.initState();
    for (final l in widget.lineas) {
      _inputs[l] = TextEditingController();
    }
    // Tras un error del backend: refresca qué series elegidas ya no están disponibles.
    if (widget.errorInicial.isNotEmpty) _refrescarDisponibilidad();
  }

  @override
  void dispose() {
    for (final c in _inputs.values) {
      c.dispose();
    }
    super.dispose();
  }

  static String _norm(String s) => s.replaceAll(RegExp(r'^ +| +$'), '');

  Future<void> _refrescarDisponibilidad() async {
    final consultas = [for (final l in widget.lineas) for (final s in l.series) (l, s)];
    if (consultas.isEmpty) return;
    try {
      final res = await Future.wait(consultas.map((c) =>
          _repo.seriesDisponibles(c.$1.articuloId, numeroSerie: c.$2.numeroSerie, size: 1, ordenOnlineId: widget.pedidoId)));
      var invalidas = false;
      for (var i = 0; i < res.length; i++) {
        final s = consultas[i].$2;
        s.invalidada = !res[i].success ||
            !(res[i].data?.items ?? const []).any((x) => x.articuloSerieId == s.articuloSerieId && x.numeroSerie == s.numeroSerie);
        invalidas = invalidas || s.invalidada;
      }
      if (mounted) setState(() {});
      if (invalidas) {
        ref.read(avisoProvider.notifier).advertencia('Alguna unidad seleccionada ya no está disponible. Revise las series antes de confirmar.');
      }
    } on ApiException {
      ref.read(avisoProvider.notifier).advertencia('No se pudo actualizar la disponibilidad de las series seleccionadas.');
    }
  }

  Future<void> _agregar(LineaSeriesPedido l) async {
    final serie = _norm(_inputs[l]!.text);
    setState(() => l.error = '');
    if (serie.isEmpty || serie.length > 100 || _agregando.contains(l) || l.cargandoDisponibles) return;
    if (!l.cantidadValida) {
      setState(() => l.error = 'La cantidad del artículo debe ser un entero positivo para capturar series.');
      return;
    }
    if (l.series.length >= l.cantidadEntera) {
      setState(() => l.error = 'La línea ya tiene ${l.cantidadEntera} series seleccionadas.');
      return;
    }
    if (widget.lineas.any((x) => x.articuloId == l.articuloId && x.series.any((s) => s.numeroSerie == serie))) {
      setState(() => l.error = 'La serie ya fue seleccionada en este pedido.');
      return;
    }
    setState(() => _agregando.add(l));
    try {
      final r = await _repo.seriesDisponibles(l.articuloId, numeroSerie: serie, size: 100, ordenOnlineId: widget.pedidoId);
      if (!mounted) return;
      final coinc = (r.data?.items ?? const []).where((s) => s.numeroSerie == serie).toList();
      if (!r.success || coinc.length != 1) {
        l.error = r.message ?? 'La serie no está disponible para este artículo.';
        return;
      }
      final s = coinc.first;
      if (widget.lineas.any((x) => x.series.any((y) => y.articuloSerieId == s.articuloSerieId))) {
        l.error = 'La serie ya fue seleccionada en este pedido.';
        return;
      }
      l.series = [...l.series, s..invalidada = false];
      _inputs[l]!.clear();
      if (l.mostrarDisponibles) unawaited(_cargarDisponibles(l, l.page));
    } on ApiException catch (e) {
      if (mounted) l.error = e.message;
    } finally {
      if (mounted) setState(() => _agregando.remove(l));
    }
  }

  Future<void> _cargarDisponibles(LineaSeriesPedido l, int page) async {
    if (l.cargandoDisponibles || l.articuloId <= 0) return;
    setState(() {
      l.cargandoDisponibles = true;
      l.errorDisponibles = '';
    });
    try {
      final r = await _repo.seriesDisponibles(l.articuloId, page: page, size: 20, ordenOnlineId: widget.pedidoId);
      if (!mounted) return;
      if (!r.success || r.data == null) {
        l.errorDisponibles = r.message ?? 'No fue posible consultar las unidades disponibles.';
      } else {
        l.disponibles = r.data!.items;
        l.page = r.data!.currentPage;
        l.totalPages = r.data!.totalPages;
      }
    } on ApiException catch (e) {
      if (mounted) l.errorDisponibles = e.message;
    } finally {
      if (mounted) setState(() => l.cargandoDisponibles = false);
    }
  }

  void _confirmar() {
    final e = PedidosWebLogic.errorSeries(widget.lineas);
    if (e != null) {
      setState(() => _error = e);
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      titulo: 'Series del pedido web',
      ancho: 1000,
      onCerrar: () => Navigator.of(context).pop(false),
      footer: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        BtnSecundario('Cancelar', onPressed: () => Navigator.of(context).pop(false)),
        const SizedBox(width: 8),
        FilledButton(onPressed: _confirmar, child: const Text('Continuar')),
      ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text(
            'Capture una serie por unidad de cada artículo serializado. Consultar no reserva la unidad; la disponibilidad se valida al confirmar la venta.',
            style: TextStyle(fontSize: 13, color: Tk.textoSuave)),
        const SizedBox(height: 8),
        if (_error.isNotEmpty) _alerta(_error),
        for (final l in widget.lineas) ...[_linea(l), const SizedBox(height: 10)],
      ]),
    );
  }

  Widget _linea(LineaSeriesPedido l) {
    final completa = l.cantidadValida && l.series.length == l.cantidadEntera;
    return _caja(
      l.descripcion,
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Align(
          alignment: Alignment.centerRight,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
                color: completa ? const Color(0xFF198754) : const Color(0xFFFFC107), borderRadius: BorderRadius.circular(4)),
            child: Text('${l.series.length} de ${l.cantidadValida ? l.cantidadEntera : l.cantidad} series',
                style: TextStyle(fontSize: 12, color: completa ? Colors.white : Colors.black)),
          ),
        ),
        if (!l.cantidadValida)
          _alerta('La cantidad del pedido no es un entero positivo; no se pueden capturar series para este artículo.', error: false),
        for (final s in l.series)
          Container(
            color: s.invalidada ? const Color(0xFFFDECEA) : null,
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(children: [
              Expanded(child: Text('${s.numeroSerie}   ID ${s.articuloSerieId}')),
              OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: Tk.bootstrapDanger, side: const BorderSide(color: Tk.bootstrapDanger)),
                onPressed: () => setState(() {
                  l.series = l.series.where((x) => x.articuloSerieId != s.articuloSerieId).toList();
                  l.error = '';
                }),
                child: const Text('Quitar'),
              ),
            ]),
          ),
        if (l.cantidadValida)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(children: [
              Expanded(
                child: SizedBox(
                  height: 36,
                  child: TextField(
                    controller: _inputs[l],
                    enabled: !_agregando.contains(l),
                    onSubmitted: (_) => _agregar(l),
                    decoration: const InputDecoration(hintText: 'Escanee o escriba la serie y presione Enter'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: _agregando.contains(l) ? null : () => _agregar(l), child: const Text('Agregar')),
            ]),
          ),
        if (l.error.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: _alerta(l.error)),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () {
              setState(() => l.mostrarDisponibles = !l.mostrarDisponibles);
              if (l.mostrarDisponibles && l.disponibles.isEmpty && !l.cargandoDisponibles) _cargarDisponibles(l, 1);
            },
            child: Text(l.mostrarDisponibles ? 'Ocultar disponibles' : 'Ver disponibles'),
          ),
        ),
        if (l.mostrarDisponibles) ...[
          Row(children: [
            BtnSecundario('Anterior', onPressed: l.cargandoDisponibles || l.page <= 1 ? null : () => _cargarDisponibles(l, l.page - 1)),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text('Página ${l.page} de ${l.totalPages == 0 ? 1 : l.totalPages}')),
            BtnSecundario('Siguiente',
                onPressed: l.cargandoDisponibles || l.page >= l.totalPages ? null : () => _cargarDisponibles(l, l.page + 1)),
            const SizedBox(width: 8),
            BtnSecundario('Actualizar', onPressed: l.cargandoDisponibles ? null : () => _cargarDisponibles(l, l.page)),
          ]),
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text('Consultar no reserva la unidad; verifique físicamente la serie antes de capturarla.',
                style: TextStyle(fontSize: 12.8, color: Tk.textoSuave)),
          ),
          if (l.errorDisponibles.isNotEmpty) _alerta(l.errorDisponibles),
          if (l.cargandoDisponibles)
            const Padding(padding: EdgeInsets.all(6), child: Text('Cargando...', style: TextStyle(color: Tk.textoSuave)))
          else if (l.disponibles.isEmpty)
            const Padding(
                padding: EdgeInsets.all(6),
                child: Text('Sin unidades disponibles en esta página', style: TextStyle(color: Tk.textoSuave)))
          else
            for (final s in l.disponibles)
              Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text('${s.numeroSerie}   ID ${s.articuloSerieId}')),
        ],
      ]),
    );
  }
}
