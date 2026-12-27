import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cloudrs_core/utils/money.dart';
import '../../application/pos_controller.dart';
import '../../data/pos_models.dart';
import '../../domain/cart_line.dart';
import 'package:cloudrs_core/ui/dialogo.dart';

/// Mensaje asociado a un artículo (se muestra al agregarlo por primera vez).
Future<void> mostrarMensajeArticulo(BuildContext context, String titulo, String mensaje) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AppDialog(
      titulo: titulo,
      ancho: 480,
      footer: Align(
        alignment: Alignment.centerRight,
        child: FilledButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Aceptar')),
      ),
      child: Text(mensaje),
    ),
  );
}

/// "Información de Artículo": precios de la línea y disponibilidad fresca.
class ArticuloInfoDialog extends ConsumerStatefulWidget {
  const ArticuloInfoDialog({super.key, required this.linea});
  final CartLine linea;

  @override
  ConsumerState<ArticuloInfoDialog> createState() => _ArticuloInfoDialogState();
}

class _ArticuloInfoDialogState extends ConsumerState<ArticuloInfoDialog> {
  ArticuloPos? _fresco;
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    ref.read(posControllerProvider.notifier).consultarArticulo(widget.linea).then((a) {
      if (!mounted) return;
      setState(() {
        _fresco = a;
        _cargando = false;
      });
    });
  }

  String _m(double? v) => v == null ? '' : formatoMoneda(v.abs());
  String _n(double? v) => v == null ? '' : (v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString());

  @override
  Widget build(BuildContext context) {
    final a = widget.linea;
    final f = _fresco;
    final noInfo = _cargando ? '…' : 'No informada';

    Widget campo(String etiqueta, String valor, {bool derecha = true}) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            SizedBox(width: 130, child: Text('$etiqueta:', textAlign: TextAlign.right, style: const TextStyle(fontSize: 13))),
            const SizedBox(width: 8),
            Expanded(
              child: SizedBox(
                height: 32,
                child: TextField(
                  readOnly: true,
                  controller: TextEditingController(text: valor),
                  textAlign: derecha ? TextAlign.right : TextAlign.left,
                  decoration: const InputDecoration(contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6)),
                ),
              ),
            ),
          ]),
        );

    final reservada = f?.cantidadReservada;
    return AppDialog(
      titulo: 'Información de Artículo',
      ancho: 760,
      footer: Align(alignment: Alignment.centerRight, child: BtnSecundario('Cerrar', onPressed: () => Navigator.of(context).pop())),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(flex: 4, child: campo('Código', a.codigo, derecha: false)),
          const SizedBox(width: 12),
          Expanded(flex: 8, child: campo('Descripción', a.descripcion, derecha: false)),
        ]),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(border: Border.all(color: const Color(0xFFDDE3EB)), borderRadius: BorderRadius.circular(6)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Información Precios', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Column(children: [
                campo('Precio', _m(a.precioCompleto)),
                campo('Precio A', _m(a.precioA)),
                campo('Precio B', _m(a.precioB)),
                campo('Precio C', _m(a.precioC)),
              ])),
              const SizedBox(width: 16),
              Expanded(child: Column(children: [
                campo('Precio de venta', _m(a.precio)),
                campo('Límite inferior', _m(a.precioLimiteInferior)),
                campo('Costo', _m(a.costo)),
                campo('Precio oferta', a.enOferta && a.precioOferta != null ? _m(a.precioOferta) : ''),
                campo('En oferta', a.enOferta ? 'Sí' : 'No'),
              ])),
            ]),
          ]),
        ),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(children: [
            campo('Disponible', _n(f?.disponible ?? a.existenciaActual ?? a.existencia)),
            campo('En ticket', _n(a.cantidad.abs())),
          ])),
          const SizedBox(width: 16),
          Expanded(child: Column(children: [
            campo('Existencia física', f?.cantidadFisica != null ? _n(f!.cantidadFisica) : noInfo),
            campo('Reservada', reservada != null ? _n(reservada) : noInfo),
          ])),
        ]),
      ]),
    );
  }
}
