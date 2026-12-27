import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/utils/money.dart';
import '../domain/cart_line.dart';
import '../domain/permisos_pos.dart';
import 'package:cloudrs_core/ui/permiso_seguridad.dart';

/// Tabla de detalle (equivale al `<table class="table table-sm">` del POS web).
class CartTable extends StatelessWidget {
  const CartTable({
    super.key,
    required this.lineas,
    required this.puedeInfo,
    required this.puedeEditarCantidad,
    required this.puedeEditarPrecio,
    required this.onInfo,
    required this.onIncrementar,
    required this.onDecrementar,
    required this.onCantidad,
    required this.onPrecio,
    required this.onQuitar,
    this.modoSeguridad = false,
    this.onConfigurar,
  });

  final List<CartLine> lineas;
  final bool puedeInfo;
  final bool puedeEditarCantidad;
  final bool puedeEditarPrecio;
  final void Function(CartLine) onInfo;
  final void Function(CartLine) onIncrementar;
  final void Function(CartLine) onDecrementar;
  final void Function(CartLine, double) onCantidad;

  /// Recibe el texto digitado y devuelve el texto final del input.
  final String Function(CartLine, String) onPrecio;
  final void Function(CartLine) onQuitar;

  /// Modo seguridad: clic derecho en info/cantidad/precio abre el panel de su permiso.
  final bool modoSeguridad;
  final void Function(String codigo, String titulo)? onConfigurar;

  static const _wInfo = 44.0;
  static const _wCodigo = 130.0;
  static const _wCant = 170.0;
  static const _wPrecio = 150.0;
  static const _wTotal = 120.0;
  static const _wImp = 56.0;
  static const _wAcc = 56.0;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Tk.bordeSuave),
        borderRadius: BorderRadius.circular(8),
        boxShadow: Tk.sombra1,
      ),
      child: Column(
        children: [
          Container(
            color: Tk.tablaHead,
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: const Row(
              children: [
                SizedBox(width: _wInfo),
                _Th('Código', width: _wCodigo),
                Expanded(child: _Th('Descripción')),
                _Th('Cantidad', width: _wCant, derecha: true),
                _Th('Precio', width: _wPrecio, derecha: true),
                _Th('Total', width: _wTotal, derecha: true),
                _Th('Imp.', width: _wImp, centro: true),
                _Th('Acciones', width: _wAcc + 20, derecha: true),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: Tk.borde),
          Expanded(
            child: lineas.isEmpty
                ? const Align(
                    alignment: Alignment.topCenter,
                    child: Padding(padding: EdgeInsets.symmetric(vertical: 14), child: Text('Sin artículos')),
                  )
                : ListView.separated(
                    itemCount: lineas.length,
                    separatorBuilder: (_, _) => const Divider(height: 1, color: Tk.bordeSuave),
                    itemBuilder: (_, i) => _fila(lineas[i], par: i.isOdd),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _fila(CartLine d, {bool par = false}) {
    final devolucion = d.cantidad < 0;
    final color = devolucion ? Tk.peligro : Tk.texto;
    final peso = d.enOferta ? FontWeight.w700 : FontWeight.w400;
    final estilo = TextStyle(color: color, fontWeight: peso, fontSize: 14);
    final sinExist = d.sinExistencia;

    return Tooltip(
      key: ObjectKey(d),
      message: sinExist ? 'Sin inventario disponible para la cantidad vendida' : '',
      child: Container(
        decoration: sinExist
            ? BoxDecoration(color: par ? Tk.filaPar : null, border: Border.all(color: Tk.peligro, width: 2), borderRadius: BorderRadius.circular(4))
            : BoxDecoration(color: par ? Tk.filaPar : null),
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            SizedBox(
              width: _wInfo,
              child: Center(
                child: PermisoSeguridad(
                  activo: modoSeguridad,
                  onConfigurar: () => onConfigurar?.call(PermisosPos.articuloInfo, 'Información de Artículo'),
                  child: _BotonCuadro(
                    icono: FontAwesomeIcons.circleInfo,
                    tooltip: puedeInfo ? 'Información del artículo' : 'Sin permiso (pos.articulos.info)',
                    onTap: puedeInfo ? () => onInfo(d) : null,
                  ),
                ),
              ),
            ),
            SizedBox(width: _wCodigo, child: Text(d.codigo, style: estilo, maxLines: 1, overflow: TextOverflow.ellipsis)),
            Expanded(child: Text(d.descripcion, style: estilo)),
            SizedBox(
              width: _wCant,
              child: Align(
                alignment: Alignment.centerRight,
                child: PermisoSeguridad(
                  activo: modoSeguridad,
                  onConfigurar: () => onConfigurar?.call(PermisosPos.editarCantidad, 'Editar cantidad'),
                  child: _CantidadField(
                    linea: d,
                    habilitado: puedeEditarCantidad,
                    onIncrementar: () => onIncrementar(d),
                    onDecrementar: () => onDecrementar(d),
                    onCambio: (v) => onCantidad(d, v),
                  ),
                ),
              ),
            ),
            SizedBox(
              width: _wPrecio,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text('L.', style: estilo),
                  const SizedBox(width: 4),
                  PermisoSeguridad(
                    activo: modoSeguridad,
                    onConfigurar: () => onConfigurar?.call(PermisosPos.editarPrecio, 'Editar Precio'),
                    child: _PrecioField(linea: d, habilitado: puedeEditarPrecio, onConfirmar: (t) => onPrecio(d, t)),
                  ),
                  if (d.enOferta)
                    const Padding(
                      padding: EdgeInsets.only(left: 4),
                      child: Tooltip(
                        message: 'Precio reducido / en oferta',
                        child: FaIcon(FontAwesomeIcons.tag, size: 12, color: Tk.bootstrapDanger),
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(width: _wTotal, child: Text(formatoMoneda(d.total), style: estilo, textAlign: TextAlign.right)),
            SizedBox(
              width: _wImp,
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: Checkbox(value: d.impuestoId > 0, onChanged: null),
                ),
              ),
            ),
            SizedBox(
              width: _wAcc + 20,
              child: Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _BotonCuadro(
                    icono: FontAwesomeIcons.xmark,
                    tooltip: 'Quitar',
                    peligro: true,
                    onTap: () => onQuitar(d),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Th extends StatelessWidget {
  const _Th(this.texto, {this.width, this.derecha = false, this.centro = false});
  final String texto;
  final double? width;
  final bool derecha;
  final bool centro;

  @override
  Widget build(BuildContext context) {
    final t = Text(
      texto,
      textAlign: centro ? TextAlign.center : (derecha ? TextAlign.right : TextAlign.left),
      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
    );
    return width == null ? t : SizedBox(width: width, child: t);
  }
}

class _BotonCuadro extends StatelessWidget {
  const _BotonCuadro({required this.icono, required this.tooltip, this.onTap, this.peligro = false});
  final FaIconData icono;
  final String tooltip;
  final VoidCallback? onTap;
  final bool peligro;

  @override
  Widget build(BuildContext context) {
    final base = peligro ? Tk.bootstrapDanger : const Color(0xFF667286);
    final activo = onTap != null;
    return Tooltip(
      message: tooltip,
      child: Opacity(
        opacity: activo ? 1 : .5,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(4),
          child: Container(
            width: 30,
            height: 28,
            decoration: BoxDecoration(border: Border.all(color: base), borderRadius: BorderRadius.circular(4)),
            child: Center(child: FaIcon(icono, size: 12, color: base)),
          ),
        ),
      ),
    );
  }
}

/// Grupo [-] [input] [+] de cantidad (`btn-group` del POS web).
class _CantidadField extends StatefulWidget {
  const _CantidadField({
    required this.linea,
    required this.habilitado,
    required this.onIncrementar,
    required this.onDecrementar,
    required this.onCambio,
  });
  final CartLine linea;
  final bool habilitado;
  final VoidCallback onIncrementar;
  final VoidCallback onDecrementar;
  final void Function(double) onCambio;

  @override
  State<_CantidadField> createState() => _CantidadFieldState();
}

class _CantidadFieldState extends State<_CantidadField> {
  late final TextEditingController _c = TextEditingController(text: _fmt(widget.linea.cantidad));
  final _foco = FocusNode();

  String _fmt(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  @override
  void initState() {
    super.initState();
    _foco.addListener(() {
      if (!_foco.hasFocus) _confirmar();
    });
  }

  @override
  void didUpdateWidget(covariant _CantidadField old) {
    super.didUpdateWidget(old);
    if (!_foco.hasFocus) _c.text = _fmt(widget.linea.cantidad);
  }

  void _confirmar() {
    final v = double.tryParse(_c.text.trim());
    if (v != null && v != widget.linea.cantidad) {
      widget.onCambio(v);
    } else {
      _c.text = _fmt(widget.linea.cantidad);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.linea.cantidad < 0 ? Tk.peligro : Tk.texto;
    Widget boton(String t, VoidCallback f, BorderRadius r) => InkWell(
          onTap: widget.habilitado ? f : null,
          child: Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFF667286)),
              borderRadius: r,
            ),
            child: Opacity(
              opacity: widget.habilitado ? 1 : .5,
              child: Text(t, style: const TextStyle(color: Color(0xFF667286), fontSize: 16)),
            ),
          ),
        );
    return Tooltip(
      message: widget.habilitado ? '' : 'Sin permiso (pos.ventas.editarcantidad)',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          boton('-', widget.onDecrementar, const BorderRadius.horizontal(left: Radius.circular(4))),
          SizedBox(
            width: 72,
            height: 30,
            child: TextField(
              controller: _c,
              focusNode: _foco,
              readOnly: !widget.habilitado,
              textAlign: TextAlign.right,
              style: TextStyle(color: color, fontSize: 14),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.\-]'))],
              onSubmitted: (_) => _foco.unfocus(),
              decoration: const InputDecoration(
                contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                border: OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: Color(0xFF667286))),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: Color(0xFF667286))),
              ),
            ),
          ),
          boton('+', widget.onIncrementar, const BorderRadius.horizontal(right: Radius.circular(4))),
        ],
      ),
    );
  }
}

class _PrecioField extends StatefulWidget {
  const _PrecioField({required this.linea, required this.habilitado, required this.onConfirmar});
  final CartLine linea;
  final bool habilitado;
  final String Function(String) onConfirmar;

  @override
  State<_PrecioField> createState() => _PrecioFieldState();
}

class _PrecioFieldState extends State<_PrecioField> {
  late final TextEditingController _c = TextEditingController(text: formatoMiles(widget.linea.precio));
  final _foco = FocusNode();

  @override
  void initState() {
    super.initState();
    _foco.addListener(() {
      if (!_foco.hasFocus) {
        _c.text = widget.onConfirmar(_c.text);
      } else {
        _c.selection = TextSelection(baseOffset: 0, extentOffset: _c.text.length);
      }
    });
  }

  @override
  void didUpdateWidget(covariant _PrecioField old) {
    super.didUpdateWidget(old);
    if (!_foco.hasFocus) _c.text = formatoMiles(widget.linea.precio);
  }

  @override
  void dispose() {
    _c.dispose();
    _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.linea;
    return Tooltip(
      message: widget.habilitado ? 'Editar precio' : 'Sin permiso (pos.ventas.editarprecio)',
      child: SizedBox(
        width: 92,
        height: 30,
        child: TextField(
          controller: _c,
          focusNode: _foco,
          readOnly: !widget.habilitado,
          style: TextStyle(
            fontSize: 14,
            color: l.cantidad < 0 ? Tk.peligro : Tk.texto,
            fontWeight: l.enOferta ? FontWeight.w700 : FontWeight.w400,
          ),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
          onSubmitted: (_) => _foco.unfocus(),
          decoration: const InputDecoration(contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 6)),
        ),
      ),
    );
  }
}
