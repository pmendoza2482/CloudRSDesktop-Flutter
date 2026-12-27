import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/utils/money.dart';
import '../../application/pos_controller.dart';
import '../../application/pos_state.dart';
import '../../data/pos_models.dart';
import 'package:cloudrs_core/ui/dialogo.dart';

/// Modal "Cobrar": captura de importes por forma de pago. Se cierra solo cuando la
/// venta queda confirmada (lo hace la pantalla al detectar `transaccionOk`).
class CobrarDialog extends ConsumerWidget {
  const CobrarDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(posControllerProvider);
    final ctrl = ref.read(posControllerProvider.notifier);
    final mov = s.esMovimiento;
    // Movimiento de caja: el efectivo sale de la caja, por eso los importes se muestran negativos.
    final cobrado = mov ? -ctrl.totalCobrado : ctrl.totalCobrado;
    final cambio = mov ? 0.0 : ctrl.cambioDisplay;
    final debitado = mov ? -(s.movimiento?.monto ?? 0) : s.total;

    void cerrar() {
      ctrl.cerrarCobro();
      if (mov) ctrl.cancelarMovimiento();
      Navigator.of(context).pop();
    }

    Future<void> aceptar() async {
      await ctrl.aceptarCobro();
      if (!context.mounted) return;
      final despues = ref.read(posControllerProvider);
      // Desembolso guardado: el POS ya se reinició.
      if (mov && !despues.esMovimiento) Navigator.of(context).pop();
    }

    return AppDialog(
      titulo: 'Cobrar',
      ancho: 760,
      altoMax: MediaQuery.sizeOf(context).height * .75,
      onCerrar: s.guardandoVenta ? null : cerrar,
      footer: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          BtnSecundario('Cancelar', onPressed: s.guardandoVenta ? null : cerrar),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: s.guardandoVenta || (s.ventaCreditoActiva && !ctrl.puedeConfirmarCredito) ? null : aceptar,
            child: s.guardandoVenta
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('Aceptar'),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Información forma de pago:', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Container(
            color: Tk.tablaHead,
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
            child: const Row(children: [
              Expanded(flex: 6, child: Text('Descripción', style: TextStyle(fontWeight: FontWeight.w700))),
              Expanded(flex: 4, child: Text('Importe', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.w700))),
            ]),
          ),
          const Divider(height: 1, color: Tk.borde),
          if (!s.cargandoFormasPago && s.formasPago.isEmpty)
            const Padding(padding: EdgeInsets.all(16), child: Center(child: Text('Sin formas de pago'))),
          for (final fp in s.formasPago)
            _FilaFormaPago(
              key: ValueKey(fp.id),
              fp: fp,
              soloLectura: mov || s.modoDevolucion || s.guardandoVenta || s.ventaCreditoActiva,
              onCambio: (v) => ctrl.setImporteFormaPago(fp, v),
              creditoActivo: s.ventaCreditoActiva,
              creditoHabilitado: !mov && ctrl.puedeSeleccionarCredito,
              onCredito: ctrl.alternarVentaCredito,
            ),
          if (s.ventaCreditoActiva) _PanelCredito(s: s, ctrl: ctrl),
          const SizedBox(height: 28),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: BoxDecoration(color: const Color(0xFF12263F), borderRadius: BorderRadius.circular(10)),
            child: Column(children: s.ventaCreditoActiva
                ? [_resumen('Total a crédito:', s.total), _resumen('Dinero recibido:', 0)]
                : [
                    _resumen('Total Debitado:', debitado),
                    _resumen('Total Cobrado:', cobrado),
                    _resumen('Cambio:', cambio, verde: true),
                  ]),
          ),
        ],
      ),
    );
  }

  Widget _resumen(String l, double v, {bool verde = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(l, style: const TextStyle(color: Color(0xFFC9D5E6), fontWeight: FontWeight.w700)),
          Text(formatoMoneda(v),
              style: TextStyle(
                color: verde ? Tk.verde : const Color(0xFFC9D5E6),
                fontWeight: FontWeight.w900,
                fontSize: verde ? 18.4 : 16,
              )),
        ]),
      );
}

class _FilaFormaPago extends StatefulWidget {
  const _FilaFormaPago({
    super.key,
    required this.fp,
    required this.soloLectura,
    required this.onCambio,
    this.creditoActivo = false,
    this.creditoHabilitado = false,
    this.onCredito,
  });
  final FormaPagoPos fp;
  final bool soloLectura, creditoActivo, creditoHabilitado;
  final VoidCallback? onCredito;
  final void Function(double) onCambio;

  @override
  State<_FilaFormaPago> createState() => _FilaFormaPagoState();
}

class _FilaFormaPagoState extends State<_FilaFormaPago> {
  late final TextEditingController _c =
      TextEditingController(text: widget.fp.total == 0 ? '' : widget.fp.total.toString());

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Tk.bordeSuave))),
      child: Row(children: [
        Expanded(flex: 6, child: Text(widget.fp.descripcion)),
        Expanded(
          flex: 4,
          child: widget.fp.esCredito
              ? SizedBox(
                  width: double.infinity,
                  child: widget.creditoActivo
                      ? FilledButton(
                          onPressed: widget.creditoHabilitado || widget.creditoActivo ? widget.onCredito : null,
                          child: const Text('Quitar crédito'))
                      : OutlinedButton(
                          onPressed: widget.creditoHabilitado ? widget.onCredito : null,
                          child: const Text('Vender a crédito')),
                )
              : SizedBox(
                  height: 32,
                  child: TextField(
                    controller: _c,
                    readOnly: widget.soloLectura,
                    textAlign: TextAlign.right,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                    onChanged: (t) => widget.onCambio(double.tryParse(t) ?? 0),
                    decoration: const InputDecoration(
                      hintText: '0.00',
                      contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    ),
                  ),
                ),
        ),
      ]),
    );
  }
}

class _PanelCredito extends StatelessWidget {
  const _PanelCredito({required this.s, required this.ctrl});
  final PosState s;
  final PosController ctrl;

  @override
  Widget build(BuildContext context) {
    final c = s.creditoCliente;
    Widget cuerpo;
    if (s.creditoCargando) {
      cuerpo = const Text('Consultando crédito del cliente...', style: TextStyle(color: Tk.textoSuave));
    } else if (s.creditoError.isNotEmpty) {
      cuerpo = Row(children: [
        Expanded(child: Text(s.creditoError, style: const TextStyle(color: Color(0xFF7C1810)))),
        BtnSecundario('Reintentar', onPressed: ctrl.cargarCreditoCliente),
      ]);
    } else if (c != null) {
      Widget dato(String t) => Expanded(child: Text(t, style: const TextStyle(fontSize: 13)));
      Widget rojo(String t) => Padding(
          padding: const EdgeInsets.only(top: 6), child: Text(t, style: const TextStyle(color: Tk.bootstrapDanger)));
      cuerpo = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(ctrl.creditoClienteNombre, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Row(children: [
          dato('Saldo pendiente: ${formatoMoneda(c.balanceCredito)}'),
          dato('Límite: ${formatoMoneda(c.limiteCredito)}'),
          dato('Disponible: ${formatoMoneda(c.disponible)}'),
          dato('Plazo: ${c.diasCredito} días'),
        ]),
        if (!c.creditoHabilitado) rojo('El cliente no tiene el crédito habilitado.'),
        if (c.ventasCreditoDisponibles == false) rojo('Las ventas a crédito no están disponibles en este momento.'),
        if (s.total > c.disponible) rojo('El total supera el crédito disponible del cliente.'),
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text('Esta venta se emitirá a crédito y generará una deuda por el total del documento.'),
        ),
      ]);
    } else {
      cuerpo = const SizedBox.shrink();
    }
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: s.creditoError.isNotEmpty ? const Color(0xFFFDECEA) : const Color(0xFFEEF2F6),
        borderRadius: BorderRadius.circular(6),
      ),
      child: cuerpo,
    );
  }
}

/// Modal "Enviar Transacción": resultado de la venta confirmada.
class TransaccionOkDialog extends ConsumerWidget {
  const TransaccionOkDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ok = ref.watch(posControllerProvider.select((s) => s.transaccionOk));
    final ctrl = ref.read(posControllerProvider.notifier);
    // El estado se limpia al cerrar; mientras el diálogo se anima de salida no debe fallar.
    if (ok == null) return const SizedBox.shrink();

    final grupos = <int, List<SerieVentaFactura>>{};
    for (final s in ok.series) {
      grupos.putIfAbsent(s.transaccionDetalleId, () => []).add(s);
    }

    void cerrar() {
      ctrl.cerrarTransaccionOk();
      Navigator.of(context).pop();
    }

    return AppDialog(
      titulo: 'Enviar Transacción',
      ancho: 560,
      onCerrar: cerrar,
      footer: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        BtnSecundario('Imprimir', icono: FontAwesomeIcons.print, onPressed: ctrl.imprimirManual),
        const SizedBox(width: 8),
        BtnSecundario('Cerrar', onPressed: cerrar),
      ]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Estado:', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(ok.mensaje, style: const TextStyle(fontSize: 32)),
          const SizedBox(height: 16),
          const Text('Cambio:', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Container(
            constraints: const BoxConstraints(minHeight: 48),
            decoration: BoxDecoration(border: Border.all(color: const Color(0xFFDDE3EB))),
            child: Row(children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Text(ok.formaPagoCambio.toUpperCase(),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 32)),
                ),
              ),
              Container(
                constraints: const BoxConstraints(minWidth: 140),
                color: Colors.black,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Text(formatoMoneda(ok.cambio),
                    textAlign: TextAlign.right,
                    style: const TextStyle(color: Tk.verde, fontWeight: FontWeight.w800, fontSize: 32)),
              ),
            ]),
          ),
          if (grupos.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text('Series y garantía', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            for (final g in grupos.entries)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(border: Border.all(color: const Color(0xFFDDE3EB)), borderRadius: BorderRadius.circular(6)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Línea ${g.key}', style: const TextStyle(fontSize: 12, color: Color(0xFF667286))),
                  for (final s in g.value)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text.rich(TextSpan(children: [
                          TextSpan(text: s.numeroSerie, style: const TextStyle(fontWeight: FontWeight.w700)),
                          TextSpan(text: ' — ${s.garantiaMeses ?? ''} meses'),
                        ]), style: const TextStyle(fontSize: 13)),
                        Text('Inicio: ${s.fechaInicioGarantia ?? ''} · Vence: ${s.fechaVencimientoGarantia ?? ''}',
                            style: const TextStyle(fontSize: 13)),
                        Text(s.garantiaCondiciones ?? '', style: const TextStyle(fontSize: 13, color: Color(0xFF667286))),
                      ]),
                    ),
                ]),
              ),
          ],
        ],
      ),
    );
  }
}
