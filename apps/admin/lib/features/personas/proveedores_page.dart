import 'dart:async';

import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cloudrs_core/ui/dialogo.dart';

import '../../data/formato.dart';
import '../../data/personas_repository.dart';
import '../../ui/catalogo/catalogo_page.dart';
import '../../ui/catalogo/catalogo_ui.dart';
import '../../ui/catalogo/personalizados.dart';
import '../shell/permisos_admin.dart';

const _max = (
  numeroCuenta: 25,
  nombres: 45,
  apellidos: 45,
  telefono: 20,
  correo: 45,
  direccion: 120,
  ciudad: 45,
  pais: 30,
  notas: 250,
  contacto: 45,
  telefonoContacto: 20,
);

/// `ProveedoresComponent`.
class ProveedoresPage extends ConsumerWidget {
  const ProveedoresPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(personasRepositoryProvider);
    return CatalogoPage<ProveedorItem>(
      titulo: 'Proveedores',
      placeholderBusqueda: 'Nombres, apellidos, teléfono...',
      cargar: (p, f) => repo.proveedores(pagina: p, filtro: f),
      idDe: (i) => i.id,
      columnas: [
        ColumnaCat.texto<ProveedorItem>('Nombres', (i) => i.nombres, flex: 2),
        ColumnaCat.texto<ProveedorItem>(
          'Apellidos',
          (i) => i.apellidos,
          flex: 2,
        ),
        ColumnaCat.texto<ProveedorItem>('Teléfono', (i) => i.telefono),
        ColumnaCat.texto<ProveedorItem>('Ciudad', (i) => i.ciudad),
        ColumnaCat.texto<ProveedorItem>('País', (i) => i.pais),
      ],
      textoNuevo: 'Nuevo proveedor',
      textoPropiedades: 'Propiedades de proveedor',
      textoEliminar: 'Eliminar proveedor',
      permisoCrear: PermisosAdmin.proveedoresCrear,
      permisoEditar: PermisosAdmin.proveedoresEditar,
      permisoEliminar: PermisosAdmin.proveedoresEliminar,
      nuevo: (c) => abrirModal(c, const ProveedorDialog()),
      editar: (c, p) async {
        try {
          final d = await repo.proveedorPorId(p.id);
          if (!c.mounted) return false;
          return await abrirModal(c, ProveedorDialog(id: p.id, detalle: d));
        } on ApiException catch (e) {
          ref.read(avisoProvider.notifier).error(e.message);
          return false;
        }
      },
    );
  }
}

class ProveedorDialog extends ConsumerStatefulWidget {
  const ProveedorDialog({super.key, this.id, this.detalle});
  final int? id;
  final Map<String, dynamic>? detalle;

  @override
  ConsumerState<ProveedorDialog> createState() => _ProveedorDialogState();
}

class _ProveedorDialogState extends ConsumerState<ProveedorDialog> {
  late final Map<String, dynamic> _d = widget.detalle ?? const {};
  String _t(String k) => (_d[k] ?? '').toString();
  late final _cuenta = TextEditingController(text: _t('numeroCuenta'));
  late final _nombres = TextEditingController(text: _t('nombres'));
  late final _apellidos = TextEditingController(text: _t('apellidos'));
  late final _tel = TextEditingController(text: _t('telefono'));
  late final _correo = TextEditingController(text: _t('correoElectronico'));
  late final _direccion = TextEditingController(text: _t('direccion'));
  late final _ciudad = TextEditingController(text: _t('ciudad'));
  late final _pais = TextEditingController(text: _t('pais'));
  late final _contacto = TextEditingController(text: _t('contacto'));
  late final _telContacto = TextEditingController(text: _t('telefonoContacto'));
  late final _notas = TextEditingController(text: _t('notas'));
  late bool _razonSocial = _d['razonSocial'] == true;
  final _pers = PersonalizadosCtl();
  bool _guardando = false;

  bool get _editar => widget.id != null;

  @override
  void initState() {
    super.initState();
    _pers.cargar(_d);
  }

  @override
  void dispose() {
    for (final c in [
      _cuenta,
      _nombres,
      _apellidos,
      _tel,
      _correo,
      _direccion,
      _ciudad,
      _pais,
      _contacto,
      _telContacto,
      _notas,
    ]) {
      c.dispose();
    }
    _pers.dispose();
    super.dispose();
  }

  Map<String, dynamic> _dto() => {
    'razonSocial': _razonSocial,
    'numeroCuenta': recortar(_cuenta.text, _max.numeroCuenta),
    'nombres': recortar(_nombres.text, _max.nombres),
    'apellidos': recortar(_apellidos.text, _max.apellidos),
    'telefono': recortar(_tel.text, _max.telefono),
    'correoElectronico': recortar(_correo.text, _max.correo),
    'direccion': recortar(_direccion.text, _max.direccion),
    'ciudad': recortar(_ciudad.text, _max.ciudad),
    'pais': recortar(_pais.text, _max.pais),
    'notas': recortar(_notas.text, _max.notas),
    'contacto': recortar(_contacto.text, _max.contacto),
    'telefonoContacto': recortar(_telContacto.text, _max.telefonoContacto),
    'modificadoPor': recortar(modificadoPorActual(ref), 91),
    ..._pers.toJson(),
  };

  Future<void> _guardar() async {
    final repo = ref.read(personasRepositoryProvider);
    final dto = _dto();
    final ok = await confirmarYGuardar(
      context,
      ref,
      titulo: _editar ? 'Actualizar proveedor' : 'Crear proveedor',
      mensaje:
          'Vas a ${_editar ? 'actualizar el proveedor seleccionado' : 'crear un nuevo proveedor'}, ¿Deseas continuar?',
      confirmar: _editar ? 'Actualizar' : 'Guardar',
      alCambiar: (g) => mounted ? setState(() => _guardando = g) : null,
      accion: () => _editar
          ? repo.actualizarProveedor(widget.id!, dto)
          : repo.crearProveedor(dto),
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  Widget _fila(List<Widget> hijos) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < hijos.length; i++) ...[
          if (i > 0) const SizedBox(width: 12),
          Expanded(child: hijos[i]),
        ],
      ],
    ),
  );

  Widget _general() => SeccionForm(
    'General',
    child: Column(
      children: [
        _fila([
          CampoTexto(
            etiqueta: 'Número de cuenta',
            controller: _cuenta,
            maxLength: _max.numeroCuenta,
          ),
          Padding(
            padding: const EdgeInsets.only(top: 22),
            child: CasillaForm(
              'Razón social',
              valor: _razonSocial,
              onCambio: (v) => setState(() => _razonSocial = v),
            ),
          ),
          const SizedBox.shrink(),
        ]),
        _fila([
          CampoTexto(
            etiqueta: 'Nombres',
            controller: _nombres,
            maxLength: _max.nombres,
          ),
          CampoTexto(
            etiqueta: 'Apellidos',
            controller: _apellidos,
            maxLength: _max.apellidos,
          ),
        ]),
        _fila([
          CampoTexto(
            etiqueta: 'Teléfono',
            controller: _tel,
            maxLength: _max.telefono,
          ),
          CampoTexto(
            etiqueta: 'Correo electrónico',
            controller: _correo,
            maxLength: _max.correo,
          ),
        ]),
        _fila([
          CampoTexto(
            etiqueta: 'Dirección',
            controller: _direccion,
            maxLength: _max.direccion,
          ),
        ]),
        _fila([
          CampoTexto(
            etiqueta: 'Ciudad',
            controller: _ciudad,
            maxLength: _max.ciudad,
          ),
          CampoTexto(etiqueta: 'País', controller: _pais, maxLength: _max.pais),
        ]),
        _fila([
          CampoTexto(
            etiqueta: 'Contacto',
            controller: _contacto,
            maxLength: _max.contacto,
          ),
          CampoTexto(
            etiqueta: 'Teléfono de contacto',
            controller: _telContacto,
            maxLength: _max.telefonoContacto,
          ),
        ]),
        _fila([
          CampoTexto(
            etiqueta: 'Notas',
            controller: _notas,
            maxLength: _max.notas,
            lineas: 3,
          ),
        ]),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final etiquetas =
        ref.watch(etiquetasPersonalizadasProvider('P')).value ??
        const <String, String>{};
    return ModalCatalogo(
      titulo: _editar ? 'Propiedades del proveedor' : 'Nuevo proveedor',
      guardarTexto: _editar ? 'Actualizar' : 'Guardar',
      guardando: _guardando,
      onGuardar: _guardar,
      ancho: 900,
      child: PestanasForm(
        etiquetas: const ['General', 'Artículos', 'Adicional'],
        cuerpo: (i) => switch (i) {
          1 =>
            _editar
                ? ArticulosProveedorTab(proveedorId: widget.id!)
                : const AlertaCat(
                    'Guarda el proveedor para consultar sus artículos',
                    tipo: 'info',
                  ),
          2 => PersonalizadosTab(ctl: _pers, etiquetas: etiquetas),
          _ => _general(),
        },
      ),
    );
  }
}

/// Pestaña "Artículos" del proveedor: artículos asociados, con búsqueda y tamaño de página.
class ArticulosProveedorTab extends ConsumerStatefulWidget {
  const ArticulosProveedorTab({super.key, required this.proveedorId});
  final int proveedorId;

  @override
  ConsumerState<ArticulosProveedorTab> createState() =>
      _ArticulosProveedorTabState();
}

class _ArticulosProveedorTabState extends ConsumerState<ArticulosProveedorTab> {
  final _busqueda = TextEditingController();
  Timer? _debounce;
  List<ArticuloProveedor> _items = [];
  int _pagina = 1, _paginas = 1, _total = 0, _tamano = 10, _solicitud = 0;
  bool _cargando = false;
  String _error = '';
  String _ultimoFiltro = '';

  @override
  void initState() {
    super.initState();
    _busqueda.addListener(() => _alBuscar(''));
    _cargar();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _busqueda.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final id = ++_solicitud;
    setState(() {
      _cargando = true;
      _error = '';
    });
    try {
      final p = await ref
          .read(personasRepositoryProvider)
          .articulosDeProveedor(
            widget.proveedorId,
            pagina: _pagina,
            tamano: _tamano,
            filtro: _busqueda.text.trim().isEmpty
                ? null
                : _busqueda.text.trim(),
          );
      if (!mounted || id != _solicitud) return;
      setState(() {
        _items = p.items;
        _total = p.total;
        _paginas = p.totalPaginas < 1 ? 1 : p.totalPaginas;
        _pagina = p.paginaActual;
      });
    } on ApiException catch (e) {
      if (!mounted || id != _solicitud) return;
      setState(() {
        _error = e.message;
        _items = [];
        _total = 0;
        _paginas = 1;
      });
    } finally {
      if (mounted && id == _solicitud) setState(() => _cargando = false);
    }
  }

  void _alBuscar(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      final f = _busqueda.text.trim();
      if (f == _ultimoFiltro) return;
      _ultimoFiltro = f;
      _pagina = 1;
      _cargar();
    });
  }

  Widget _celda(
    String t, {
    int flex = 1,
    bool derecha = false,
    bool negrita = false,
  }) => Expanded(
    flex: flex,
    child: Text(
      t,
      textAlign: derecha ? TextAlign.right : TextAlign.left,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontWeight: negrita ? FontWeight.w600 : null),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: CampoTexto(
                etiqueta: 'Buscar artículos',
                controller: _busqueda,
                hint: 'Código o descripción',
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 110,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const EtiquetaCampo('Por página'),
                  DropdownButtonFormField<int>(
                    initialValue: _tamano,
                    decoration: const InputDecoration(isDense: true),
                    items: [
                      for (final s in const [10, 20, 50])
                        DropdownMenuItem(value: s, child: Text('$s')),
                    ],
                    onChanged: (v) {
                      _tamano = v ?? 10;
                      _pagina = 1;
                      _cargar();
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_error.isNotEmpty) AlertaCat(_error, accion: _cargar),
        if (_cargando)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Cargando artículos...',
              style: TextStyle(color: Tk.textoSuave),
            ),
          ),
        Container(
          decoration: BoxDecoration(border: Border.all(color: Tk.bordeSuave)),
          child: Column(
            children: [
              Container(
                color: const Color(0xFFF1F3F6),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    _celda('Código', negrita: true),
                    _celda('Descripción', flex: 3, negrita: true),
                    _celda('Impuesto', derecha: true, negrita: true),
                    _celda('Costo', derecha: true, negrita: true),
                  ],
                ),
              ),
              if (_items.isEmpty && !_cargando && _error.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(18),
                  child: Text(
                    'No hay artículos asociados al proveedor.',
                    style: TextStyle(color: Tk.textoSuave),
                  ),
                )
              else
                for (var i = 0; i < _items.length; i++)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: i.isOdd ? Tk.filaPar : Colors.white,
                      border: const Border(
                        top: BorderSide(color: Tk.bordeSuave),
                      ),
                    ),
                    child: Row(
                      children: [
                        _celda(_items[i].codigo),
                        _celda(_items[i].descripcion, flex: 3),
                        _celda(
                          _items[i].impuesto == null
                              ? '—'
                              : numeroFmt(_items[i].impuesto),
                          derecha: true,
                        ),
                        _celda(
                          _items[i].costo == null
                              ? '—'
                              : dineroL(_items[i].costo),
                          derecha: true,
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(
              'Página $_pagina de $_paginas · Total: $_total',
              style: const TextStyle(fontSize: 13, color: Tk.textoSuave),
            ),
            const Spacer(),
            BtnSecundario(
              'Anterior',
              onPressed: _pagina <= 1 || _cargando
                  ? null
                  : () {
                      _pagina--;
                      _cargar();
                    },
            ),
            const SizedBox(width: 6),
            BtnSecundario(
              'Siguiente',
              onPressed: _pagina >= _paginas || _cargando
                  ? null
                  : () {
                      _pagina++;
                      _cargar();
                    },
            ),
          ],
        ),
      ],
    );
  }
}
