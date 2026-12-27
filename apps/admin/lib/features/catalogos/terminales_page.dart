import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/dialogo.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:printing/printing.dart';

import '../../data/catalogos_repository.dart';
import '../../ui/catalogo/catalogo_page.dart';
import '../../ui/catalogo/catalogo_ui.dart';
import '../shell/permisos_admin.dart';

/// Lista de impresoras instaladas en este equipo (en la web era un listado de ejemplo).
typedef ListadorImpresoras = Future<List<String>> Function();

final listadorImpresorasProvider = Provider<ListadorImpresoras>(
  (ref) => () async {
    final l = await Printing.listPrinters();
    return [for (final p in l) p.name]
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  },
);

/// `TerminalesComponent`.
class TerminalesPage extends ConsumerWidget {
  const TerminalesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(catalogosRepositoryProvider);
    return CatalogoPage<TerminalItem>(
      titulo: 'Terminales',
      placeholderBusqueda: 'Número, descripción...',
      cargar: (p, f) => repo.terminales(pagina: p, filtro: f),
      idDe: (i) => i.id,
      columnas: [
        ColumnaCat<TerminalItem>(
          titulo: 'Número',
          celda: (i) => Text('${i.numero}'),
          orden: (i) => i.numero,
        ),
        ColumnaCat.texto<TerminalItem>(
          'Descripción',
          (i) => i.descripcion,
          flex: 2,
        ),
        ColumnaCat.casilla<TerminalItem>('Impresora 1', (i) => i.impresora1),
        ColumnaCat.casilla<TerminalItem>('Impresora 2', (i) => i.impresora2),
      ],
      textoNuevo: 'Nueva terminal',
      textoPropiedades: 'Propiedades de terminal',
      textoEliminar: 'Eliminar terminal',
      permisoCrear: PermisosAdmin.terminalesCrear,
      permisoEditar: PermisosAdmin.terminalesEditar,
      permisoEliminar: PermisosAdmin.terminalesEliminar,
      nuevo: (c) => abrirModal(c, const TerminalDialog()),
      editar: (c, t) async {
        try {
          final datos = await repo.terminalPorNumero(t);
          if (!c.mounted) return false;
          return await abrirModal(c, TerminalDialog(id: t.id, datos: datos));
        } on ApiException catch (e) {
          ref.read(avisoProvider.notifier).error(e.message);
          return false;
        }
      },
    );
  }
}

const _opcionesImpresion = [
  (0, 'No imprimir'),
  (1, 'Imprimir automaticamente el recibo'),
  (2, 'Preguntar al usuario imprimir el recibo'),
];
const _opcionesDriver = [(false, 'windows'), (true, 'printeragente')];

class TerminalDialog extends ConsumerStatefulWidget {
  const TerminalDialog({super.key, this.id, this.datos});
  final int? id;
  final TerminalDatos? datos;

  @override
  ConsumerState<TerminalDialog> createState() => _TerminalDialogState();
}

class _TerminalDialogState extends ConsumerState<TerminalDialog> {
  static const _maxDescripcion = 50,
      _maxImpresora = 100,
      _maxModificadoPor = 91;
  late final TerminalDatos _d = widget.datos ?? const TerminalDatos();
  late final _numero = TextEditingController(
    text: _d.numero == 0 ? '' : '${_d.numero}',
  );
  late final _descripcion = TextEditingController(text: _d.descripcion);
  late final _imp1 = TextEditingController(text: _d.impresora1Nombre);
  late final _imp2 = TextEditingController(text: _d.impresora2Nombre);
  late int _op1 = _d.impresora1Opciones, _op2 = _d.impresora2Opciones;
  late bool _drv1 = _d.impresora1Driver, _drv2 = _d.impresora2Driver;
  bool _guardando = false;

  bool get _editar => widget.id != null;

  @override
  void dispose() {
    _numero.dispose();
    _descripcion.dispose();
    _imp1.dispose();
    _imp2.dispose();
    super.dispose();
  }

  Future<void> _buscarImpresora(TextEditingController destino) async {
    List<String> lista;
    try {
      lista = await ref.read(listadorImpresorasProvider)();
    } catch (_) {
      ref
          .read(avisoProvider.notifier)
          .error('No fue posible obtener las impresoras instaladas.');
      return;
    }
    if (!mounted) return;
    final nombre = await showDialog<String>(
      context: context,
      builder: (_) => _BuscarImpresoraDialog(nombres: lista),
    );
    if (nombre != null) setState(() => destino.text = nombre);
  }

  Future<void> _guardar() async {
    final aviso = ref.read(avisoProvider.notifier);
    final numero = int.tryParse(_numero.text.trim()) ?? 0;
    final descripcion = _descripcion.text.trim();
    if (numero <= 0) return aviso.error('El número es obligatorio.');
    if (descripcion.isEmpty) {
      return aviso.error('La descripción es obligatoria.');
    }

    final repo = ref.read(catalogosRepositoryProvider);
    final datos = TerminalDatos(
      numero: numero,
      descripcion: recortar(descripcion, _maxDescripcion),
      recibo1Id: _d.recibo1Id,
      impresora1Nombre: recortar(_imp1.text, _maxImpresora),
      impresora1Opciones: _op1,
      impresora1Driver: _drv1,
      recibo2Id: _d.recibo2Id,
      impresora2Nombre: recortar(_imp2.text, _maxImpresora),
      impresora2Opciones: _op2,
      impresora2Driver: _drv2,
    );
    final por = recortar(modificadoPorActual(ref), _maxModificadoPor);
    final ok = await confirmarYGuardar(
      context,
      ref,
      titulo: _editar ? 'Actualizar terminal' : 'Crear terminal',
      mensaje:
          'Vas a ${_editar ? 'actualizar la terminal seleccionada' : 'crear una nueva terminal'}, ¿Deseas continuar?',
      confirmar: _editar ? 'Actualizar' : 'Guardar',
      alCambiar: (g) => mounted ? setState(() => _guardando = g) : null,
      accion: () => _editar
          ? repo.actualizarTerminal(widget.id!, datos, por)
          : repo.crearTerminal(datos, por),
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  Widget _impresora(
    TextEditingController nombre,
    int op,
    ValueChanged<int> cambiaOp,
    bool drv,
    ValueChanged<bool> cambiaDrv,
  ) {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        children: [
          CampoTexto(
            etiqueta: 'Nombre de impresora',
            controller: nombre,
            maxLength: _maxImpresora,
            sufijo: IconButton(
              tooltip: 'Buscar impresora',
              icon: const FaIcon(FontAwesomeIcons.magnifyingGlass, size: 13),
              onPressed: () => _buscarImpresora(nombre),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const EtiquetaCampo('Opciones de impresión'),
                    DropdownButtonFormField<int>(
                      initialValue: op,
                      isExpanded: true,
                      decoration: const InputDecoration(isDense: true),
                      items: [
                        for (final o in _opcionesImpresion)
                          DropdownMenuItem(value: o.$1, child: Text(o.$2)),
                      ],
                      onChanged: (v) => cambiaOp(v ?? 0),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const EtiquetaCampo('Driver de impresión'),
                    DropdownButtonFormField<bool>(
                      initialValue: drv,
                      isExpanded: true,
                      decoration: const InputDecoration(isDense: true),
                      items: [
                        for (final o in _opcionesDriver)
                          DropdownMenuItem(value: o.$1, child: Text(o.$2)),
                      ],
                      onChanged: (v) => cambiaDrv(v ?? false),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ModalCatalogo(
    titulo: _editar ? 'Propiedades de la terminal' : 'Nueva terminal',
    guardarTexto: _editar ? 'Actualizar' : 'Guardar',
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
                  etiqueta: 'Número',
                  controller: _numero,
                  numerico: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 3,
                child: CampoTexto(
                  etiqueta: 'Descripción',
                  controller: _descripcion,
                  maxLength: _maxDescripcion,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        DefaultTabController(
          length: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelColor: Tk.primario,
                tabs: [
                  Tab(text: 'Impresora 1'),
                  Tab(text: 'Impresora 2'),
                ],
              ),
              // Los dos paneles se mantienen montados para conservar lo escrito al cambiar de pestaña.
              Builder(
                builder: (ctx) {
                  final tab = DefaultTabController.of(ctx);
                  return ListenableBuilder(
                    listenable: tab,
                    builder: (_, _) => IndexedStack(
                      index: tab.index,
                      children: [
                        _impresora(
                          _imp1,
                          _op1,
                          (v) => setState(() => _op1 = v),
                          _drv1,
                          (v) => setState(() => _drv1 = v),
                        ),
                        _impresora(
                          _imp2,
                          _op2,
                          (v) => setState(() => _op2 = v),
                          _drv2,
                          (v) => setState(() => _drv2 = v),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _BuscarImpresoraDialog extends StatefulWidget {
  const _BuscarImpresoraDialog({required this.nombres});
  final List<String> nombres;

  @override
  State<_BuscarImpresoraDialog> createState() => _BuscarImpresoraDialogState();
}

class _BuscarImpresoraDialogState extends State<_BuscarImpresoraDialog> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = _q.text.trim().toLowerCase();
    final lista = t.isEmpty
        ? widget.nombres
        : widget.nombres.where((n) => n.toLowerCase().contains(t)).toList();
    return AppDialog(
      titulo: 'Buscar impresora',
      ancho: 520,
      footer: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          BtnSecundario('Cerrar', onPressed: () => Navigator.of(context).pop()),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _q,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              isDense: true,
              hintText: 'Nombre de la impresora...',
              prefixIcon: Icon(Icons.search, size: 18),
            ),
          ),
          const SizedBox(height: 10),
          if (lista.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(
                child: Text(
                  'No hay impresoras',
                  style: TextStyle(color: Tk.textoSuave),
                ),
              ),
            )
          else
            for (final n in lista)
              ListTile(
                dense: true,
                title: Text(n),
                onTap: () => Navigator.of(context).pop(n),
              ),
        ],
      ),
    );
  }
}
