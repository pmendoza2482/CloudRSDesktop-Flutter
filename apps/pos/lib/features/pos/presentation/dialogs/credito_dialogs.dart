import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/utils/money.dart';
import '../../application/credito_controller.dart';
import '../../application/solicitud_engine.dart';
import '../pending_alerts.dart';
import 'buscar_dialog.dart';
import 'package:cloudrs_core/ui/dialogo.dart';

/// Campo de texto que conserva lo que se está escribiendo y solo adopta el valor externo
/// cuando no tiene el foco (p. ej. al marcar "pagar completo").
class _CampoNum extends StatefulWidget {
  const _CampoNum({super.key, required this.valor, required this.onChanged, this.invalido = false, this.enabled = true});
  final String valor;
  final ValueChanged<String> onChanged;
  final bool invalido, enabled;

  @override
  State<_CampoNum> createState() => _CampoNumState();
}

class _CampoNumState extends State<_CampoNum> {
  late final TextEditingController _c = TextEditingController(text: widget.valor);
  final _f = FocusNode();

  @override
  void didUpdateWidget(_CampoNum old) {
    super.didUpdateWidget(old);
    if (!_f.hasFocus && _c.text != widget.valor) _c.text = widget.valor;
  }

  @override
  void dispose() {
    _c.dispose();
    _f.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 32,
        child: TextField(
          controller: _c,
          focusNode: _f,
          enabled: widget.enabled,
          textAlign: TextAlign.right,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
          onChanged: widget.onChanged,
          decoration: InputDecoration(
            hintText: '0.00',
            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            enabledBorder: widget.invalido
                ? const OutlineInputBorder(borderSide: BorderSide(color: Tk.bootstrapDanger))
                : null,
          ),
        ),
      );
}

Widget _celda(String t, {double? w, bool b = false, TextAlign a = TextAlign.left}) {
  final x = Text(t, textAlign: a, overflow: TextOverflow.ellipsis, style: b ? const TextStyle(fontWeight: FontWeight.w700) : null);
  return w == null ? Expanded(child: x) : SizedBox(width: w, child: x);
}

Widget _cabecera(List<Widget> hijos) => Container(color: Tk.tablaHead, padding: const EdgeInsets.all(8), child: Row(children: hijos));

Widget _fila(List<Widget> hijos) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Tk.bordeSuave))),
      child: Row(children: hijos),
    );

Widget _alertaError(String t, {VoidCallback? reintentar}) => Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: const Color(0xFFFDECEA), borderRadius: BorderRadius.circular(6)),
      child: Row(children: [
        Expanded(child: Text(t, style: const TextStyle(color: Color(0xFF7C1810)))),
        if (reintentar != null) BtnSecundario('Reintentar', onPressed: reintentar),
      ]),
    );

Widget _resumen(List<(String, double, bool)> filas) => Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(color: const Color(0xFF12263F), borderRadius: BorderRadius.circular(10)),
      child: Column(children: [
        for (final f in filas)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text(f.$1, style: const TextStyle(color: Color(0xFFC9D5E6), fontWeight: FontWeight.w700)),
              Text(formatoMoneda(f.$2),
                  style: TextStyle(color: f.$3 ? Tk.verde : const Color(0xFFC9D5E6), fontWeight: FontWeight.w900, fontSize: f.$3 ? 18.4 : 16)),
            ]),
          ),
      ]),
    );

Widget _alertaSolicitud(SolicitudEstado s, String titulo, String reintentar, VoidCallback consultar, VoidCallback reint) {
  final p = s.pendiente;
  if (p == null) {
    return s.mensaje.isEmpty ? const SizedBox.shrink() : _alertaError(s.mensaje);
  }
  return AlertaVentaPendiente(
    solicitudId: p.solicitudId,
    mensaje: s.mensaje,
    ocupado: s.consultando || s.guardando || s.bloqueada,
    onConsultar: consultar,
    onReintentar: reint,
    titulo: titulo,
    reintentar: reintentar,
  );
}

// ===========================================================================
// Cobro de crédito (F: "Pagar crédito")
// ===========================================================================

Future<void> mostrarCobroCredito(BuildContext context, WidgetRef ref) async {
  final ctrl = ref.read(cobroCreditoProvider.notifier);
  if (!await ctrl.puedeAbrir() || !context.mounted) return;
  final c = await mostrarBuscarCliente(context, ref);
  if (c == null || !context.mounted) return;
  ctrl.seleccionarCliente(c);
  await showDialog<void>(context: context, barrierDismissible: false, builder: (_) => const _CobroCreditoDialog());
  ctrl.cerrar();
}

class _CobroCreditoDialog extends ConsumerWidget {
  const _CobroCreditoDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(cobroCreditoProvider);
    final ctrl = ref.read(cobroCreditoProvider.notifier);
    ref.listen<bool>(cobroCreditoProvider.select((x) => x.abierto), (prev, abierto) {
      if (prev == true && !abierto && Navigator.of(context).canPop()) Navigator.of(context).pop();
    });
    final enCobro = s.paso == PasoCobro.cobrar;
    final ocupado = s.solicitud.guardando;

    void cancelar() {
      if (ocupado) return;
      ctrl.cerrar();
      Navigator.of(context).pop();
    }

    return AppDialog(
      titulo: enCobro ? 'Cobrar' : 'Cobro de crédito',
      ancho: enCobro ? 760 : 1000,
      altoMax: MediaQuery.sizeOf(context).height * .8,
      onCerrar: cancelar,
      footer: enCobro ? _footerCobro(s, ctrl, ocupado) : _footerFacturas(s, ctrl, cancelar),
      child: enCobro ? _cuerpoCobro(s, ctrl) : _cuerpoFacturas(context, ref, s, ctrl),
    );
  }

  Widget _footerFacturas(CobroCreditoState s, CobroCreditoController ctrl, VoidCallback cancelar) {
    return Row(children: [
      Text('Página ${s.pagina} de ${s.totalPaginas == 0 ? 1 : s.totalPaginas}', style: const TextStyle(color: Tk.textoSuave, fontSize: 13)),
      const SizedBox(width: 8),
      BtnSecundario('Anterior', onPressed: s.pagina <= 1 || s.pendCargando ? null : () => ctrl.cargarPendientes(s.pagina - 1)),
      const SizedBox(width: 6),
      BtnSecundario('Siguiente', onPressed: s.pagina >= s.totalPaginas || s.pendCargando ? null : () => ctrl.cargarPendientes(s.pagina + 1)),
      const SizedBox(width: 16),
      Text('Total seleccionado: ${formatoMoneda(s.totalSeleccionado)} (${s.seleccionados} factura(s))'),
      const Spacer(),
      BtnSecundario('Cancelar', onPressed: cancelar),
      const SizedBox(width: 8),
      FilledButton(
        onPressed: s.previsualizando || s.pendCargando || s.seleccionados == 0 ? null : ctrl.aceptarSeleccion,
        child: Text(s.previsualizando ? 'Previsualizando...' : 'Aceptar'),
      ),
    ]);
  }

  Widget _footerCobro(CobroCreditoState s, CobroCreditoController ctrl, bool ocupado) {
    return Row(mainAxisAlignment: MainAxisAlignment.end, children: [
      BtnSecundario('Volver', onPressed: ocupado || s.solicitud.pendiente != null ? null : ctrl.volverASeleccion),
      const SizedBox(width: 8),
      FilledButton(
        onPressed: ocupado || s.mediosCargando || s.mediosError.isNotEmpty || s.medios.isEmpty ? null : ctrl.confirmar,
        child: ocupado
            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : const Text('Aceptar'),
      ),
    ]);
  }

  Widget _cuerpoFacturas(BuildContext context, WidgetRef ref, CobroCreditoState s, CobroCreditoController ctrl) {
    final c = s.cliente;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c?.nombreCompleto ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
            if (s.infoCargando)
              const Text('Consultando balance...', style: TextStyle(color: Tk.textoSuave, fontSize: 13))
            else if (s.info != null)
              Text(
                'Balance pendiente: ${formatoMoneda(s.info!.balanceCredito)}${s.info!.creditoHabilitado ? '' : ' · Crédito deshabilitado'}',
                style: const TextStyle(fontSize: 13),
              ),
          ]),
        ),
        BtnSecundario('Cambiar cliente', onPressed: () async {
          final nuevo = await mostrarBuscarCliente(context, ref);
          if (nuevo != null) ctrl.seleccionarCliente(nuevo);
        }),
      ]),
      const SizedBox(height: 10),
      _alertaSolicitud(s.solicitud, 'Cobro de crédito', 'Reintentar mismo cobro', ctrl.consultarPendiente, ctrl.reintentarPendiente),
      if (s.pendCargando) const Padding(padding: EdgeInsets.all(16), child: Center(child: Text('Cargando facturas pendientes...'))),
      if (!s.pendCargando && s.pendError.isNotEmpty) _alertaError(s.pendError, reintentar: () => ctrl.cargarPendientes(s.pagina)),
      if (!s.pendCargando && s.pendError.isEmpty) ...[
        _cabecera([
          _celda('Pagar', w: 60, b: true),
          _celda('Transacción', w: 100, b: true),
          _celda('Vencimiento', w: 110, b: true),
          _celda('Importe original', w: 130, b: true, a: TextAlign.right),
          _celda('Saldo pendiente', w: 130, b: true, a: TextAlign.right),
          const Spacer(),
          _celda('Abono', w: 140, b: true, a: TextAlign.right),
        ]),
        if (s.pendientes.isEmpty)
          const Padding(padding: EdgeInsets.all(20), child: Center(child: Text('Este cliente no tiene facturas pendientes'))),
        for (final p in s.pendientes)
          _fila([
            SizedBox(
              width: 60,
              child: Checkbox(value: ctrl.filaCompleta(p), onChanged: (v) => ctrl.alternarFactura(p, v ?? false)),
            ),
            _celda('${p.transaccionId}', w: 100),
            _celda(p.fechaVencimiento.length >= 10 ? p.fechaVencimiento.substring(0, 10) : p.fechaVencimiento, w: 110),
            _celda(formatoMoneda(p.importeOriginal), w: 130, a: TextAlign.right),
            _celda(formatoMoneda(p.saldoPendiente), w: 130, a: TextAlign.right),
            const Spacer(),
            SizedBox(
              width: 140,
              child: _CampoNum(
                key: ValueKey('ab${p.id}'),
                valor: s.seleccion[p.id]?.texto ?? '',
                invalido: ctrl.filaInvalida(p),
                onChanged: (t) => ctrl.cambiarMonto(p, t),
              ),
            ),
          ]),
      ],
    ]);
  }

  Widget _cuerpoCobro(CobroCreditoState s, CobroCreditoController ctrl) {
    final ocupado = s.solicitud.guardando;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(s.cliente?.nombreCompleto ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
      Text('Balance: ${formatoMoneda(s.ctxBalanceAnterior)} → ${formatoMoneda(s.ctxBalancePosterior)}',
          style: const TextStyle(fontSize: 13, color: Tk.textoSuave)),
      const SizedBox(height: 10),
      const Text('Información forma de pago:', style: TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      if (s.mediosCargando) const Padding(padding: EdgeInsets.all(12), child: Text('Cargando medios de pago...')),
      if (s.mediosError.isNotEmpty) _alertaError(s.mediosError, reintentar: ctrl.cargarMedios),
      _cabecera([_celda('Descripción', b: true), _celda('Importe', w: 200, b: true, a: TextAlign.right)]),
      for (final m in s.medios)
        _fila([
          _celda(m.descripcion),
          SizedBox(
            width: 200,
            child: _CampoNum(
              key: ValueKey('m${m.id}'),
              valor: m.monto == 0 ? '' : m.monto.toString(),
              enabled: !ocupado,
              onChanged: (t) => ctrl.cambiarMedio(m, double.tryParse(t.replaceAll(',', '')) ?? 0),
            ),
          ),
        ]),
      _alertaSolicitud(s.solicitud, 'Cobro', 'Reintentar mismo cobro', ctrl.consultarPendiente, ctrl.reintentarPendiente),
      _resumen([
        ('Total a abonar:', s.ctxTotal, false),
        ('Total recibido:', s.totalRecibido, false),
        ('Cambio:', s.excedente, true),
      ]),
    ]);
  }
}

// ===========================================================================
// Devolución de venta a crédito
// ===========================================================================

Future<void> mostrarDevolucionCredito(BuildContext context, WidgetRef ref) async {
  final ctrl = ref.read(devolucionCreditoProvider.notifier);
  if (!await ctrl.puedeAbrir() || !context.mounted) return;
  ctrl.abrir();
  await showDialog<void>(context: context, barrierDismissible: false, builder: (_) => const _DevolucionCreditoDialog());
  ctrl.cerrar();
}

class _DevolucionCreditoDialog extends ConsumerStatefulWidget {
  const _DevolucionCreditoDialog();

  @override
  ConsumerState<_DevolucionCreditoDialog> createState() => _DevolucionCreditoDialogState();
}

class _DevolucionCreditoDialogState extends ConsumerState<_DevolucionCreditoDialog> {
  final _venta = TextEditingController();
  final _motivo = TextEditingController();

  @override
  void dispose() {
    _venta.dispose();
    _motivo.dispose();
    super.dispose();
  }

  DevolucionCreditoController get _c => ref.read(devolucionCreditoProvider.notifier);

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(devolucionCreditoProvider);
    ref.listen<bool>(devolucionCreditoProvider.select((x) => x.abierto), (prev, abierto) {
      if (prev == true && !abierto && Navigator.of(context).canPop()) Navigator.of(context).pop();
    });
    final ocupado = s.solicitud.guardando;
    void cancelar() {
      if (ocupado) return;
      _c.cerrar();
      Navigator.of(context).pop();
    }

    return AppDialog(
      titulo: 'Devolución de venta a crédito',
      ancho: 1000,
      altoMax: MediaQuery.sizeOf(context).height * .85,
      onCerrar: cancelar,
      footer: _footer(s, ocupado, cancelar),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (s.error.isNotEmpty) _alertaError(s.error),
        _alertaSolicitud(s.solicitud, 'Devolución', 'Reintentar misma devolución', _c.consultarPendiente, _c.reintentarPendiente),
        switch (s.paso) {
          PasoDev.consulta => _consulta(s),
          PasoDev.seleccion => _seleccion(s),
          PasoDev.confirmar => _confirmar(s, ocupado),
        },
      ]),
    );
  }

  Widget _footer(DevolucionCreditoState s, bool ocupado, VoidCallback cancelar) {
    final pendiente = s.solicitud.pendiente != null;
    switch (s.paso) {
      case PasoDev.consulta:
        return Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          BtnSecundario('Cancelar', onPressed: cancelar),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: s.cargando || (int.tryParse(_venta.text.trim()) ?? 0) <= 0 ? null : () => _c.consultar(int.parse(_venta.text.trim())),
            child: Text(s.cargando ? 'Consultando...' : 'Consultar'),
          ),
        ]);
      case PasoDev.seleccion:
        return Row(children: [
          BtnSecundario('Otra venta', onPressed: _c.otraVenta),
          const Spacer(),
          BtnSecundario('Cancelar', onPressed: cancelar),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: _c.puedePrevisualizar && !s.previsualizando ? _c.aceptarSeleccion : null,
            child: Text(s.previsualizando ? 'Previsualizando...' : 'Aceptar'),
          ),
        ]);
      case PasoDev.confirmar:
        final p = s.preview;
        final falta = p != null && p.reintegro > 0 && (s.medioId == null || s.mediosCargando || s.mediosError.isNotEmpty);
        return Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          BtnSecundario('Volver', onPressed: ocupado || pendiente ? null : _c.volverASeleccion),
          const SizedBox(width: 8),
          BtnSecundario('Cancelar', onPressed: ocupado ? null : cancelar),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: ocupado || pendiente || falta || !DevolucionCreditoController.motivoValido(_motivo.text)
                ? null
                : () => _c.confirmar(_motivo.text),
            child: ocupado
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('Confirmar devolución'),
          ),
        ]);
    }
  }

  Widget _consulta(DevolucionCreditoState s) => Row(children: [
        const Text('Número de venta a crédito '),
        const SizedBox(width: 8),
        SizedBox(
          width: 200,
          height: 36,
          child: TextField(
            controller: _venta,
            autofocus: true,
            enabled: !s.cargando,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) {
              final v = int.tryParse(_venta.text.trim()) ?? 0;
              if (v > 0) _c.consultar(v);
            },
          ),
        ),
      ]);

  Widget _seleccion(DevolucionCreditoState s) {
    final d = s.disponible;
    if (d == null) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Venta #${d.transaccionId} · Total ${formatoMoneda(d.total)} · Saldo pendiente ${formatoMoneda(d.saldoPendiente)}',
          style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      _cabecera([
        _celda('', w: 50),
        _celda('Descripción', b: true),
        _celda('Vendida', w: 80, b: true, a: TextAlign.right),
        _celda('Devuelta', w: 80, b: true, a: TextAlign.right),
        _celda('Disponible', w: 90, b: true, a: TextAlign.right),
        _celda('Precio', w: 100, b: true, a: TextAlign.right),
        _celda('A devolver', w: 120, b: true, a: TextAlign.right),
      ]),
      for (final l in d.lineas)
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _fila([
            SizedBox(
              width: 50,
              child: Checkbox(
                value: _c.lineaSeleccionada(l),
                onChanged: l.cantidadDisponible <= 0 ? null : (v) => _c.alternarLinea(l, v ?? false),
              ),
            ),
            _celda(l.descripcion),
            _celda('${l.cantidad}', w: 80, a: TextAlign.right),
            _celda('${l.cantidadDevuelta}', w: 80, a: TextAlign.right),
            _celda('${l.cantidadDisponible}', w: 90, a: TextAlign.right),
            _celda(formatoMoneda(l.precio), w: 100, a: TextAlign.right),
            SizedBox(
              width: 120,
              child: l.requiereSerie
                  ? Text('${s.seleccion[l.transaccionDetalleId]?.series.length ?? 0} serie(s)', textAlign: TextAlign.right)
                  : _CampoNum(
                      key: ValueKey('dv${l.transaccionDetalleId}'),
                      valor: s.seleccion[l.transaccionDetalleId]?.cantidad?.toString() ?? '',
                      invalido: _c.lineaInvalida(l),
                      enabled: l.cantidadDisponible > 0,
                      onChanged: (t) => _c.cambiarCantidad(l, t),
                    ),
            ),
          ]),
          if (l.requiereSerie)
            Padding(
              padding: const EdgeInsets.only(left: 50, bottom: 6),
              child: Wrap(spacing: 8, children: [
                for (final se in l.series)
                  FilterChip(
                    label: Text(se.numeroSerie),
                    selected: s.seleccion[l.transaccionDetalleId]?.series.contains(se.id) ?? false,
                    onSelected: se.disponible ? (v) => _c.alternarSerie(l, se.id, v) : null,
                  ),
              ]),
            ),
        ]),
      if (d.envioDisponible > 0)
        CheckboxListTile(
          value: s.envio,
          onChanged: (v) => _c.alternarEnvio(v ?? false),
          title: Text('Devolver envío (${formatoMoneda(d.envioDisponible)})'),
          controlAffinity: ListTileControlAffinity.leading,
          dense: true,
        ),
    ]);
  }

  Widget _confirmar(DevolucionCreditoState s, bool ocupado) {
    final p = s.preview;
    if (p == null) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _cabecera([_celda('Descripción', b: true), _celda('Cantidad', w: 90, b: true, a: TextAlign.right), _celda('Total', w: 120, b: true, a: TextAlign.right)]),
      for (final l in p.lineas) _fila([_celda(l.descripcion), _celda('${l.cantidad}', w: 90, a: TextAlign.right), _celda(formatoMoneda(l.total), w: 120, a: TextAlign.right)]),
      _resumen([
        ('Total devuelto:', p.total, false),
        ('Reducción de deuda:', p.reduccionDeuda, false),
        ('Saldo posterior:', p.saldoPosterior, false),
        ('Reintegro al cliente:', p.reintegro, true),
      ]),
      const SizedBox(height: 14),
      if (p.reintegro > 0) ...[
        const Text('Medio de reintegro'),
        const SizedBox(height: 4),
        if (s.mediosCargando) const Text('Cargando medios...'),
        if (s.mediosError.isNotEmpty) _alertaError(s.mediosError, reintentar: _c.cargarMedios),
        DropdownButtonFormField<int>(
          initialValue: s.medioId,
          items: [for (final m in s.medios) DropdownMenuItem(value: m.id, child: Text(m.descripcion))],
          onChanged: ocupado ? null : _c.elegirMedio,
          decoration: const InputDecoration(isDense: true),
        ),
        const SizedBox(height: 10),
      ],
      const Text('Motivo (3 a 500 caracteres)'),
      const SizedBox(height: 4),
      TextField(
        controller: _motivo,
        maxLength: 500,
        minLines: 2,
        maxLines: 3,
        enabled: !ocupado,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(counterText: ''),
      ),
    ]);
  }
}
