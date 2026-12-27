import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/catalogos_repository.dart';
import '../../ui/catalogo/catalogo_page.dart';
import '../../ui/catalogo/catalogo_ui.dart';
import '../shell/permisos_admin.dart';

/// `FormasPagoComponent`: la web solo permite editar (no crear ni eliminar).
class FormasPagoPage extends ConsumerWidget {
  const FormasPagoPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(catalogosRepositoryProvider);
    return CatalogoPage<FormaPago>(
      titulo: 'Formas de Pago',
      placeholderBusqueda: 'Código, descripción...',
      cargar: (p, f) => repo.formasPago(pagina: p, filtro: f),
      idDe: (i) => i.id,
      columnas: [
        ColumnaCat.texto<FormaPago>('Código', (i) => i.codigo),
        ColumnaCat.texto<FormaPago>(
          'Descripción',
          (i) => i.descripcion,
          flex: 2,
        ),
        ColumnaCat<FormaPago>(
          titulo: 'Orden',
          celda: (i) => Text('${i.orden}'),
          orden: (i) => i.orden,
        ),
        ColumnaCat.casilla<FormaPago>('Mostrar en POS', (i) => i.mostrarEnPos),
        ColumnaCat.casilla<FormaPago>('Mostrar en Web', (i) => i.mostrarEnWeb),
      ],
      textoNuevo: 'Nueva forma de pago',
      textoPropiedades: 'Propiedades de forma de pago',
      textoEliminar: 'Eliminar forma de pago',
      permisoCrear: PermisosAdmin.formasPagoCrear,
      permisoEditar: PermisosAdmin.formasPagoEditar,
      permisoEliminar: PermisosAdmin.formasPagoEliminar,
      editar: (c, i) => abrirModal(c, FormaPagoDialog(forma: i)),
    );
  }
}

class FormaPagoDialog extends ConsumerStatefulWidget {
  const FormaPagoDialog({super.key, required this.forma});
  final FormaPago forma;

  @override
  ConsumerState<FormaPagoDialog> createState() => _FormaPagoDialogState();
}

class _FormaPagoDialogState extends ConsumerState<FormaPagoDialog> {
  static const _maxCodigo = 15, _maxDescripcion = 50, _maxModificadoPor = 91;
  late final _codigo = TextEditingController(text: widget.forma.codigo);
  late final _descripcion = TextEditingController(
    text: widget.forma.descripcion,
  );
  late final _orden = TextEditingController(text: '${widget.forma.orden}');
  late bool _pos = widget.forma.mostrarEnPos;
  late bool _credito = widget.forma.esCredito;
  late bool _web = widget.forma.esCredito ? false : widget.forma.mostrarEnWeb;
  bool _guardando = false;

  @override
  void dispose() {
    _codigo.dispose();
    _descripcion.dispose();
    _orden.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final aviso = ref.read(avisoProvider.notifier);
    final codigo = _codigo.text.trim(), descripcion = _descripcion.text.trim();
    if (codigo.isEmpty) return aviso.error('El código es obligatorio.');
    if (descripcion.isEmpty) {
      return aviso.error('La descripción es obligatoria.');
    }

    final repo = ref.read(catalogosRepositoryProvider);
    final dto = {
      'codigo': recortar(codigo, _maxCodigo),
      'descripcion': recortar(descripcion, _maxDescripcion),
      'ordenVisualizacion': int.tryParse(_orden.text.trim()) ?? 0,
      'mostrarEnPos': _pos,
      'mostrarEnWeb': _credito ? false : _web,
      'esCredito': _credito,
      'modificadoPor': recortar(modificadoPorActual(ref), _maxModificadoPor),
    };
    final ok = await confirmarYGuardar(
      context,
      ref,
      titulo: 'Actualizar forma de pago',
      mensaje:
          'Vas a actualizar la forma de pago seleccionada, ¿Deseas continuar?',
      confirmar: 'Actualizar',
      alCambiar: (g) => mounted ? setState(() => _guardando = g) : null,
      accion: () => repo.actualizarFormaPago(widget.forma.id, dto),
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  Widget _check(
    String texto,
    bool valor,
    ValueChanged<bool>? cambio, {
    String? nota,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      InkWell(
        onTap: cambio == null ? null : () => cambio(!valor),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Checkbox(
              value: valor,
              onChanged: cambio == null ? null : (v) => cambio(v ?? false),
            ),
            Text(texto),
          ],
        ),
      ),
      if (nota != null)
        Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Text(
            nota,
            style: const TextStyle(fontSize: 12, color: Tk.textoSuave),
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) => ModalCatalogo(
    titulo: 'Propiedades de la forma de pago',
    guardarTexto: 'Actualizar',
    guardando: _guardando,
    onGuardar: _guardar,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SeccionForm(
          'General',
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: CampoTexto(
                  etiqueta: 'Código',
                  controller: _codigo,
                  requerido: true,
                  maxLength: _maxCodigo,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: CampoTexto(
                  etiqueta: 'Descripción',
                  controller: _descripcion,
                  requerido: true,
                  maxLength: _maxDescripcion,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: CampoTexto(
                  etiqueta: 'Orden de visualización',
                  controller: _orden,
                  numerico: true,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SeccionForm(
          'Visibilidad',
          child: Wrap(
            spacing: 28,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.start,
            children: [
              _check('Mostrar en POS', _pos, (v) => setState(() => _pos = v)),
              _check(
                'Mostrar en Web',
                _web,
                _credito ? null : (v) => setState(() => _web = v),
                nota: _credito
                    ? 'No disponible para formas de pago a crédito'
                    : null,
              ),
              _check(
                'Es crédito',
                _credito,
                (v) => setState(() {
                  _credito = v;
                  if (v) _web = false;
                }),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
