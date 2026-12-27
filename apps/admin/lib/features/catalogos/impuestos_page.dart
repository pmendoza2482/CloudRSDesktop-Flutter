import 'package:cloudrs_core/ui/notificaciones.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/catalogos_repository.dart';
import '../../ui/catalogo/catalogo_page.dart';
import '../../ui/catalogo/catalogo_ui.dart';
import '../shell/permisos_admin.dart';

/// `ImpuestosComponent`.
class ImpuestosPage extends ConsumerWidget {
  const ImpuestosPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(catalogosRepositoryProvider);
    return CatalogoPage<Impuesto>(
      titulo: 'Impuestos',
      placeholderBusqueda: 'Código, descripción...',
      cargar: (p, f) => repo.impuestos(pagina: p, filtro: f),
      idDe: (i) => i.id,
      columnas: [
        ColumnaCat.texto<Impuesto>('Código', (i) => i.codigo),
        ColumnaCat.texto<Impuesto>(
          'Descripción',
          (i) => i.descripcion,
          flex: 2,
        ),
        ColumnaCat<Impuesto>(
          titulo: 'Porcentaje',
          celda: (i) => Text('${i.porcentaje}'),
          orden: (i) => i.porcentaje,
        ),
      ],
      textoNuevo: 'Nuevo impuesto',
      textoPropiedades: 'Propiedades de impuesto',
      textoEliminar: 'Eliminar impuesto',
      permisoCrear: PermisosAdmin.impuestosCrear,
      permisoEditar: PermisosAdmin.impuestosEditar,
      permisoEliminar: PermisosAdmin.impuestosEliminar,
      nuevo: (c) => abrirModal(c, const ImpuestoDialog()),
      editar: (c, i) => abrirModal(c, ImpuestoDialog(impuesto: i)),
    );
  }
}

class ImpuestoDialog extends ConsumerStatefulWidget {
  const ImpuestoDialog({super.key, this.impuesto});
  final Impuesto? impuesto;

  @override
  ConsumerState<ImpuestoDialog> createState() => _ImpuestoDialogState();
}

class _ImpuestoDialogState extends ConsumerState<ImpuestoDialog> {
  static const _maxCodigo = 15, _maxDescripcion = 25, _maxModificadoPor = 91;
  late final _codigo = TextEditingController(
    text: widget.impuesto?.codigo ?? '',
  );
  late final _descripcion = TextEditingController(
    text: widget.impuesto?.descripcion ?? '',
  );
  late final _porcentaje = TextEditingController(
    text: widget.impuesto == null ? '0' : '${widget.impuesto!.porcentaje}',
  );
  bool _guardando = false;

  bool get _editar => widget.impuesto != null;

  @override
  void dispose() {
    _codigo.dispose();
    _descripcion.dispose();
    _porcentaje.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final aviso = ref.read(avisoProvider.notifier);
    final codigo = _codigo.text.trim(), descripcion = _descripcion.text.trim();
    final pct = double.tryParse(_porcentaje.text.trim());
    if (codigo.isEmpty) return aviso.error('El código es obligatorio.');
    if (descripcion.isEmpty) {
      return aviso.error('La descripción es obligatoria.');
    }
    if (pct == null) return aviso.error('El porcentaje es obligatorio.');

    final repo = ref.read(catalogosRepositoryProvider);
    final por = recortar(modificadoPorActual(ref), _maxModificadoPor);
    final c = recortar(codigo, _maxCodigo),
        d = recortar(descripcion, _maxDescripcion);
    final ok = await confirmarYGuardar(
      context,
      ref,
      titulo: _editar ? 'Actualizar impuesto' : 'Crear impuesto',
      mensaje:
          'Vas a ${_editar ? 'actualizar el impuesto seleccionado' : 'crear un nuevo impuesto'}, ¿Deseas continuar?',
      confirmar: _editar ? 'Actualizar' : 'Guardar',
      alCambiar: (g) => mounted ? setState(() => _guardando = g) : null,
      accion: () => _editar
          ? repo.actualizarImpuesto(
              widget.impuesto!.id,
              codigo: c,
              descripcion: d,
              porcentaje: pct,
              modificadoPor: por,
            )
          : repo.crearImpuesto(
              codigo: c,
              descripcion: d,
              porcentaje: pct,
              modificadoPor: por,
            ),
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) => ModalCatalogo(
    titulo: _editar ? 'Propiedades del impuesto' : 'Nuevo impuesto',
    guardarTexto: _editar ? 'Actualizar' : 'Guardar',
    guardando: _guardando,
    onGuardar: _guardar,
    ancho: 640,
    child: SeccionForm(
      'General',
      child: Column(
        children: [
          Row(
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
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: CampoTexto(
                  etiqueta: 'Porcentaje',
                  controller: _porcentaje,
                  requerido: true,
                  numerico: true,
                  decimal: true,
                ),
              ),
              const Spacer(flex: 2),
            ],
          ),
        ],
      ),
    ),
  );
}
