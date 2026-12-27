import 'package:cloudrs_core/ui/notificaciones.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/catalogos_repository.dart';
import '../../ui/catalogo/catalogo_page.dart';
import '../../ui/catalogo/catalogo_ui.dart';
import '../shell/permisos_admin.dart';

/// `FlujoCajaTiposComponent`.
class FlujoCajaTiposPage extends ConsumerWidget {
  const FlujoCajaTiposPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(catalogosRepositoryProvider);
    return CatalogoPage<FlujoCajaTipo>(
      titulo: 'Flujo de Caja Tipos',
      placeholderBusqueda: 'Código, descripción, tipo...',
      cargar: (p, f) => repo.flujoCajaTipos(pagina: p, filtro: f),
      idDe: (i) => i.id,
      columnas: [
        ColumnaCat.texto<FlujoCajaTipo>('Código', (i) => i.codigo),
        ColumnaCat.texto<FlujoCajaTipo>(
          'Descripción',
          (i) => i.descripcion,
          flex: 2,
        ),
        ColumnaCat.texto<FlujoCajaTipo>('Tipo', (i) => i.tipoDescripcion),
      ],
      textoNuevo: 'Nuevo tipo de flujo de caja',
      textoPropiedades: 'Propiedades de tipo de flujo de caja',
      textoEliminar: 'Eliminar tipo de flujo de caja',
      permisoCrear: PermisosAdmin.flujoCajaTiposCrear,
      permisoEditar: PermisosAdmin.flujoCajaTiposEditar,
      permisoEliminar: PermisosAdmin.flujoCajaTiposEliminar,
      nuevo: (c) => abrirModal(c, const FlujoCajaTipoDialog()),
      editar: (c, i) => abrirModal(c, FlujoCajaTipoDialog(tipo: i)),
    );
  }
}

class FlujoCajaTipoDialog extends ConsumerStatefulWidget {
  const FlujoCajaTipoDialog({super.key, this.tipo});
  final FlujoCajaTipo? tipo;

  @override
  ConsumerState<FlujoCajaTipoDialog> createState() =>
      _FlujoCajaTipoDialogState();
}

class _FlujoCajaTipoDialogState extends ConsumerState<FlujoCajaTipoDialog> {
  static const _maxCodigo = 15, _maxDescripcion = 50;
  late final _codigo = TextEditingController(text: widget.tipo?.codigo ?? '');
  late final _descripcion = TextEditingController(
    text: widget.tipo?.descripcion ?? '',
  );
  late int _tipo = widget.tipo?.tipo ?? 1;
  bool _guardando = false;

  bool get _editar => widget.tipo != null;

  @override
  void dispose() {
    _codigo.dispose();
    _descripcion.dispose();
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
    final c = recortar(codigo, _maxCodigo),
        d = recortar(descripcion, _maxDescripcion);
    final ok = await confirmarYGuardar(
      context,
      ref,
      titulo: _editar
          ? 'Actualizar tipo de flujo de caja'
          : 'Crear tipo de flujo de caja',
      mensaje:
          'Vas a ${_editar ? 'actualizar el tipo de flujo de caja seleccionado' : 'crear un nuevo tipo de flujo de caja'}, ¿Deseas continuar?',
      confirmar: _editar ? 'Actualizar' : 'Guardar',
      alCambiar: (g) => mounted ? setState(() => _guardando = g) : null,
      accion: () => _editar
          ? repo.actualizarFlujoCajaTipo(
              widget.tipo!.id,
              codigo: c,
              descripcion: d,
              tipo: _tipo,
            )
          : repo.crearFlujoCajaTipo(codigo: c, descripcion: d, tipo: _tipo),
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) => ModalCatalogo(
    titulo: _editar
        ? 'Propiedades del tipo de flujo de caja'
        : 'Nuevo tipo de flujo de caja',
    guardarTexto: _editar ? 'Actualizar' : 'Guardar',
    guardando: _guardando,
    onGuardar: _guardar,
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const EtiquetaCampo('Tipo', requerido: true),
                    DropdownButtonFormField<int>(
                      initialValue: _tipo,
                      isDense: true,
                      decoration: const InputDecoration(isDense: true),
                      items: const [
                        DropdownMenuItem(value: 1, child: Text('Retiro')),
                        DropdownMenuItem(value: 2, child: Text('Gasto')),
                      ],
                      onChanged: (v) => setState(() => _tipo = v ?? 1),
                    ),
                  ],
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
