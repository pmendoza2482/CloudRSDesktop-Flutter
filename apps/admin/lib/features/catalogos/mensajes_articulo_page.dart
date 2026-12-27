import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/ui/avisos_host.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/catalogos_repository.dart';
import '../../ui/catalogo/catalogo_page.dart';
import '../../ui/catalogo/catalogo_ui.dart';
import '../shell/permisos_admin.dart';

final _fechaHora = DateFormat('dd/MM/yyyy HH:mm');
String _fmt(DateTime? d) => d == null ? '' : _fechaHora.format(d.toLocal());

/// `ArticuloMensajesComponent`: la única con eliminación implementada en la web.
class MensajesArticuloPage extends ConsumerWidget {
  const MensajesArticuloPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(catalogosRepositoryProvider);
    return CatalogoPage<ArticuloMensaje>(
      titulo: 'Mensaje Artículos',
      placeholderBusqueda: 'Título, mensaje...',
      cargar: (p, f) => repo.mensajes(pagina: p, filtro: f),
      idDe: (i) => i.id,
      columnas: [
        ColumnaCat.texto<ArticuloMensaje>('Título', (i) => i.titulo),
        ColumnaCat.texto<ArticuloMensaje>('Mensaje', (i) => i.mensaje, flex: 3),
        ColumnaCat.texto<ArticuloMensaje>(
          'Modificado por',
          (i) => i.modificadoPor ?? '',
          ordenable: false,
        ),
        ColumnaCat<ArticuloMensaje>(
          titulo: 'Última modificación',
          flex: 2,
          celda: (i) => Text(_fmt(i.fechaModificacion ?? i.fechaCreacion)),
        ),
      ],
      textoNuevo: 'Nuevo mensaje',
      textoPropiedades: 'Propiedades de mensaje de artículo',
      textoEliminar: 'Eliminar mensaje de artículo',
      permisoCrear: PermisosAdmin.articuloMensajesCrear,
      permisoEditar: PermisosAdmin.articuloMensajesEditar,
      permisoEliminar: PermisosAdmin.articuloMensajesEliminar,
      nuevo: (c) => abrirModal(c, const MensajeDialog()),
      editar: (c, m) async {
        try {
          final completo = await repo.mensajePorId(m.id);
          if (!c.mounted) return false;
          return await abrirModal(c, MensajeDialog(mensaje: completo));
        } on ApiException catch (e) {
          ref.read(avisoProvider.notifier).error(e.message);
          return false;
        }
      },
      eliminar: (c, m) async {
        final ok = await confirmarDialogo(
          c,
          titulo: 'Eliminar mensaje de artículo',
          mensaje:
              'Vas a eliminar el mensaje "${m.titulo}", ¿Deseas continuar?',
          confirmar: 'Eliminar',
        );
        if (!ok) return false;
        try {
          ref
              .read(avisoProvider.notifier)
              .exito(await repo.eliminarMensaje(m.id));
          return true;
        } on ApiException catch (e) {
          ref.read(avisoProvider.notifier).error(e.message);
          return false;
        }
      },
    );
  }
}

class MensajeDialog extends ConsumerStatefulWidget {
  const MensajeDialog({super.key, this.mensaje});
  final ArticuloMensaje? mensaje;

  @override
  ConsumerState<MensajeDialog> createState() => _MensajeDialogState();
}

class _MensajeDialogState extends ConsumerState<MensajeDialog> {
  static const _maxTitulo = 25, _maxMensaje = 80, _maxModificadoPor = 91;
  late final _titulo = TextEditingController(
    text: widget.mensaje?.titulo ?? '',
  );
  late final _texto = TextEditingController(
    text: widget.mensaje?.mensaje ?? '',
  );
  late final _modificadoPor = TextEditingController(
    text: widget.mensaje?.modificadoPor ?? '',
  );
  late final _fecha = TextEditingController(
    text: _fmt(
      widget.mensaje?.fechaModificacion ?? widget.mensaje?.fechaCreacion,
    ),
  );
  bool _guardando = false;

  bool get _editar => widget.mensaje != null;

  @override
  void dispose() {
    _titulo.dispose();
    _texto.dispose();
    _modificadoPor.dispose();
    _fecha.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final aviso = ref.read(avisoProvider.notifier);
    final titulo = _titulo.text.trim(), texto = _texto.text.trim();
    if (titulo.isEmpty) return aviso.error('El título es obligatorio.');
    if (texto.isEmpty) return aviso.error('El mensaje es obligatorio.');

    final repo = ref.read(catalogosRepositoryProvider);
    final por = recortar(modificadoPorActual(ref), _maxModificadoPor);
    final t = recortar(titulo, _maxTitulo), m = recortar(texto, _maxMensaje);
    final ok = await confirmarYGuardar(
      context,
      ref,
      titulo: _editar
          ? 'Actualizar mensaje de artículo'
          : 'Crear mensaje de artículo',
      mensaje:
          'Vas a ${_editar ? 'actualizar el mensaje de artículo seleccionado' : 'crear un nuevo mensaje de artículo'}, ¿Deseas continuar?',
      confirmar: _editar ? 'Actualizar' : 'Guardar',
      alCambiar: (g) => mounted ? setState(() => _guardando = g) : null,
      accion: () => _editar
          ? repo.actualizarMensaje(
              widget.mensaje!.id,
              titulo: t,
              mensaje: m,
              modificadoPor: por,
            )
          : repo.crearMensaje(titulo: t, mensaje: m, modificadoPor: por),
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.mensaje;
    return ModalCatalogo(
      titulo: _editar
          ? 'Propiedades del mensaje de artículo'
          : 'Nuevo mensaje de artículo',
      guardarTexto: _editar ? 'Actualizar' : 'Guardar',
      guardando: _guardando,
      onGuardar: _guardar,
      child: SeccionForm(
        'General',
        child: Column(
          children: [
            CampoTexto(
              etiqueta: 'Título',
              controller: _titulo,
              requerido: true,
              maxLength: _maxTitulo,
            ),
            const SizedBox(height: 12),
            CampoTexto(
              etiqueta: 'Mensaje',
              controller: _texto,
              requerido: true,
              maxLength: _maxMensaje,
              lineas: 3,
            ),
            if (m != null) ...[
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: CampoTexto(
                      etiqueta: 'Modificado por',
                      controller: _modificadoPor,
                      soloLectura: true,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: CampoTexto(
                      etiqueta: 'Última modificación',
                      controller: _fecha,
                      soloLectura: true,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
