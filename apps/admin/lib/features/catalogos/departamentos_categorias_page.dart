import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/dialogo.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../../data/catalogos_repository.dart';
import '../../ui/admin_ui.dart';
import '../../ui/catalogo/catalogo_ui.dart';
import '../shell/permisos_admin.dart';

/// `DepartamentosCategoriasComponent`: dos paneles; las categorías dependen del departamento
/// seleccionado. "Propiedades" es de solo lectura y "Eliminar" no está implementado en la web.
class DepartamentosCategoriasPage extends ConsumerStatefulWidget {
  const DepartamentosCategoriasPage({super.key});

  @override
  ConsumerState<DepartamentosCategoriasPage> createState() =>
      _DepartamentosCategoriasPageState();
}

class _DepartamentosCategoriasPageState
    extends ConsumerState<DepartamentosCategoriasPage> {
  List<Departamento> _deptos = [], _cats = [];
  int _dPag = 1, _dTotal = 0, _dPags = 1, _cPag = 1, _cTotal = 0, _cPags = 1;
  int? _deptoSel, _catSel;
  bool _cargandoD = false, _cargandoC = false;
  String? _error;
  bool _dAsc = true;
  String _dCol = '';

  CatalogosRepository get _repo => ref.read(catalogosRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _cargarDeptos();
  }

  Departamento? get _depto =>
      _deptos.where((d) => d.id == _deptoSel).firstOrNull;
  Departamento? get _cat => _cats.where((d) => d.id == _catSel).firstOrNull;

  Future<void> _cargarDeptos() async {
    setState(() {
      _cargandoD = true;
      _error = null;
    });
    try {
      final p = await _repo.departamentos(pagina: _dPag);
      if (!mounted) return;
      setState(() {
        _deptos = _ordenarD(p.items);
        _dTotal = p.total;
        _dPag = p.paginaActual;
        _dPags = p.totalPaginas < 1 ? 1 : p.totalPaginas;
        if (_depto == null) {
          _deptoSel = null;
          _cats = [];
          _catSel = null;
          _cTotal = 0;
          _cPags = 1;
        }
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      ref.read(avisoProvider.notifier).error(e.message);
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _cargandoD = false);
    }
  }

  Future<void> _cargarCats() async {
    final id = _deptoSel;
    if (id == null) return;
    setState(() => _cargandoC = true);
    try {
      final p = await _repo.categorias(id, pagina: _cPag);
      if (!mounted || _deptoSel != id) return;
      setState(() {
        _cats = p.items;
        _cTotal = p.total;
        _cPag = p.paginaActual;
        _cPags = p.totalPaginas < 1 ? 1 : p.totalPaginas;
        if (_cat == null) _catSel = null;
      });
    } on ApiException catch (e) {
      if (mounted) ref.read(avisoProvider.notifier).error(e.message);
    } finally {
      if (mounted) setState(() => _cargandoC = false);
    }
  }

  List<Departamento> _ordenarD(List<Departamento> src) {
    if (_dCol.isEmpty) return src;
    final dir = _dAsc ? 1 : -1;
    String k(Departamento d) =>
        (_dCol == 'codigo' ? d.codigo : d.nombre).toLowerCase();
    return [...src]..sort((a, b) => dir * k(a).compareTo(k(b)));
  }

  void _sortD(String col) => setState(() {
    if (_dCol == col) {
      _dAsc = !_dAsc;
    } else {
      _dCol = col;
      _dAsc = true;
    }
    _deptos = _ordenarD(_deptos);
  });

  void _selDepto(Departamento d) {
    if (_deptoSel == d.id) return;
    setState(() {
      _deptoSel = d.id;
      _catSel = null;
      _cats = [];
      _cPag = 1;
    });
    _cargarCats();
  }

  Future<void> _crearDepto() async {
    final ok = await abrirModal(
      context,
      const _NuevoDialog(esCategoria: false),
    );
    if (ok && mounted) _cargarDeptos();
  }

  Future<void> _crearCat() async {
    final d = _depto;
    if (d == null) {
      return ref
          .read(avisoProvider.notifier)
          .advertencia(
            'Debe seleccionar un departamento antes de crear una categoría.',
          );
    }
    final ok = await abrirModal(
      context,
      _NuevoDialog(esCategoria: true, departamentoId: d.id),
    );
    if (ok && mounted) _cargarCats();
  }

  void _props(Departamento? d, String titulo) {
    if (d == null) return;
    showDialog<void>(
      context: context,
      builder: (_) => AppDialog(
        titulo: titulo,
        ancho: 420,
        footer: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            BtnSecundario(
              'Cerrar',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
        child: Column(
          children: [
            CampoTexto(
              etiqueta: 'Código',
              controller: TextEditingController(text: d.codigo),
              soloLectura: true,
            ),
            const SizedBox(height: 10),
            CampoTexto(
              etiqueta: 'Nombre',
              controller: TextEditingController(text: d.nombre),
              soloLectura: true,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Departamentos y Categorías',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(_error!, style: const TextStyle(color: Tk.peligro)),
            ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, c) {
              final deptos = _panelDeptos(), cats = _panelCats();
              if (c.maxWidth < 900) {
                return Column(
                  children: [deptos, const SizedBox(height: 12), cats],
                );
              }
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: deptos),
                    const SizedBox(width: 12),
                    Expanded(child: cats),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _panelDeptos() => _Panel(
    titulo: 'Departamentos',
    cargando: _cargandoD,
    items: _deptos,
    seleccionado: _deptoSel,
    vacio: 'No hay departamentos',
    onSel: _selDepto,
    onOrden: _sortD,
    colOrden: _dCol,
    asc: _dAsc,
    pagina: _dPag,
    paginas: _dPags,
    total: _dTotal,
    onAnterior: _dPag > 1 && !_cargandoD
        ? () {
            _dPag--;
            _cargarDeptos();
          }
        : null,
    onSiguiente: _dPag < _dPags && !_cargandoD
        ? () {
            _dPag++;
            _cargarDeptos();
          }
        : null,
    agregar: _crearDepto,
    propiedades: _depto == null ? null : () => _props(_depto, 'Departamento'),
    eliminarHabilitado: _depto != null,
    permisos: (
      PermisosAdmin.departamentosCrear,
      PermisosAdmin.departamentosEditar,
      PermisosAdmin.departamentosEliminar,
    ),
    nombres: ('departamento', 'departamento', 'departamento'),
  );

  Widget _panelCats() => _Panel(
    titulo: 'Categorías',
    cargando: _cargandoC,
    items: _cats,
    seleccionado: _catSel,
    vacio: 'No hay categorías',
    onSel: (c) => setState(() => _catSel = c.id),
    pagina: _cPag,
    paginas: _cPags,
    total: _cTotal,
    sinDepto: _deptoSel == null,
    onAnterior: _cPag > 1 && !_cargandoC && _deptoSel != null
        ? () {
            _cPag--;
            _cargarCats();
          }
        : null,
    onSiguiente: _cPag < _cPags && !_cargandoC && _deptoSel != null
        ? () {
            _cPag++;
            _cargarCats();
          }
        : null,
    agregar: _deptoSel == null ? null : _crearCat,
    propiedades: _cat == null ? null : () => _props(_cat, 'Categoría'),
    eliminarHabilitado: _cat != null,
    permisos: (
      PermisosAdmin.categoriasCrear,
      PermisosAdmin.categoriasEditar,
      PermisosAdmin.categoriasEliminar,
    ),
    nombres: ('categoría', 'categoría', 'categoría'),
  );
}

/// Un panel (tarjeta con barra de acciones, tabla y paginación).
class _Panel extends StatelessWidget {
  const _Panel({
    required this.titulo,
    required this.cargando,
    required this.items,
    required this.seleccionado,
    required this.vacio,
    required this.onSel,
    required this.pagina,
    required this.paginas,
    required this.total,
    required this.onAnterior,
    required this.onSiguiente,
    required this.agregar,
    required this.propiedades,
    required this.eliminarHabilitado,
    required this.permisos,
    required this.nombres,
    this.onOrden,
    this.colOrden = '',
    this.asc = true,
    this.sinDepto = false,
  });

  final String titulo, vacio, colOrden;
  final bool cargando, eliminarHabilitado, asc, sinDepto;
  final List<Departamento> items;
  final int? seleccionado;
  final void Function(Departamento) onSel;
  final void Function(String)? onOrden;
  final int pagina, paginas, total;
  final VoidCallback? onAnterior, onSiguiente, agregar, propiedades;
  final (String, String, String) permisos, nombres;

  Widget _th(String texto, String col, {int flex = 1}) {
    final ordenable = onOrden != null;
    final activo = colOrden == col;
    final t = Text(
      texto,
      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
    );
    return Expanded(
      flex: flex,
      child: ordenable
          ? InkWell(
              onTap: () => onOrden!(col),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  t,
                  const SizedBox(width: 6),
                  FaIcon(
                    !activo
                        ? FontAwesomeIcons.sort
                        : (asc
                              ? FontAwesomeIcons.sortUp
                              : FontAwesomeIcons.sortDown),
                    size: 11,
                    color: activo ? Tk.primario : Tk.textoSuave,
                  ),
                ],
              ),
            )
          : t,
    );
  }

  @override
  Widget build(BuildContext context) {
    final singular = titulo == 'Departamentos' ? 'departamento' : 'categoría';
    return TarjetaErp(
      padding: EdgeInsets.zero,
      child: VeloCarga(
        cargando: cargando,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    titulo,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SepBarra(),
                  BotonBarra(
                    icono: FontAwesomeIcons.plus,
                    texto: 'Agregar',
                    colorIcono: Tk.primario,
                    onPressed: agregar,
                    permiso: permisos.$1,
                    tituloPermiso: 'Agregar $singular',
                  ),
                  BotonBarra(
                    icono: FontAwesomeIcons.penToSquare,
                    texto: 'Propiedades',
                    colorIcono: Tk.primario,
                    onPressed: propiedades,
                    permiso: permisos.$2,
                    tituloPermiso: 'Propiedades de $singular',
                  ),
                  const SepBarra(),
                  BotonBarra(
                    icono: FontAwesomeIcons.trash,
                    texto: 'Eliminar',
                    colorIcono: Tk.peligro,
                    onPressed: eliminarHabilitado ? () {} : null,
                    permiso: permisos.$3,
                    tituloPermiso: 'Eliminar $singular',
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: Tk.bordeSuave),
            Container(
              color: const Color(0xFFF1F3F6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  _th('Código', 'codigo'),
                  _th('Nombre', 'nombre', flex: 3),
                ],
              ),
            ),
            const Divider(height: 1, color: Tk.bordeSuave),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.all(18),
                child: Center(
                  child: Text(
                    cargando ? '' : vacio,
                    style: const TextStyle(color: Tk.textoSuave),
                  ),
                ),
              )
            else
              for (var i = 0; i < items.length; i++)
                InkWell(
                  onTap: () => onSel(items[i]),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: items[i].id == seleccionado
                          ? Tk.primarioSutil
                          : (i.isOdd ? Tk.filaPar : Colors.white),
                      border: const Border(
                        bottom: BorderSide(color: Tk.bordeSuave),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            items[i].codigo,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Expanded(
                          flex: 3,
                          child: Text(
                            items[i].nombre,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: 6,
                spacing: 12,
                children: [
                  Text(
                    '${sinDepto ? 'Seleccione un departamento' : 'Página $pagina de $paginas'}   Total: $total',
                    style: const TextStyle(fontSize: 13, color: Tk.textoSuave),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      BtnSecundario('Anterior', onPressed: onAnterior),
                      const SizedBox(width: 6),
                      BtnSecundario('Siguiente', onPressed: onSiguiente),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NuevoDialog extends ConsumerStatefulWidget {
  const _NuevoDialog({required this.esCategoria, this.departamentoId});
  final bool esCategoria;
  final int? departamentoId;

  @override
  ConsumerState<_NuevoDialog> createState() => _NuevoDialogState();
}

class _NuevoDialogState extends ConsumerState<_NuevoDialog> {
  static const _maxCodigo = 15, _maxNombre = 30, _maxModificadoPor = 91;
  final _codigo = TextEditingController(), _nombre = TextEditingController();
  bool _guardando = false;

  @override
  void dispose() {
    _codigo.dispose();
    _nombre.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final cat = widget.esCategoria;
    final aviso = ref.read(avisoProvider.notifier);
    final codigo = _codigo.text.trim(), nombre = _nombre.text.trim();
    if (codigo.isEmpty || nombre.isEmpty) {
      return aviso.advertencia(
        'Debe ingresar el código y el nombre ${cat ? 'de la categoría' : 'del departamento'}.',
      );
    }
    final repo = ref.read(catalogosRepositoryProvider);
    final por = recortar(modificadoPorActual(ref), _maxModificadoPor);
    final c = recortar(codigo, _maxCodigo), n = recortar(nombre, _maxNombre);
    setState(() => _guardando = true);
    try {
      final msg = cat
          ? await repo.crearCategoria(
              codigo: c,
              nombre: n,
              departamentoId: widget.departamentoId!,
              modificadoPor: por,
            )
          : await repo.crearDepartamento(
              codigo: c,
              nombre: n,
              modificadoPor: por,
            );
      aviso.exito(msg);
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      aviso.error(e.message);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) => ModalCatalogo(
    titulo: widget.esCategoria ? 'Nueva categoría' : 'Nuevo departamento',
    guardarTexto: 'Guardar',
    guardando: _guardando,
    onGuardar: _guardar,
    ancho: 420,
    child: Column(
      children: [
        CampoTexto(
          etiqueta: 'Código',
          controller: _codigo,
          maxLength: _maxCodigo,
        ),
        const SizedBox(height: 10),
        CampoTexto(
          etiqueta: 'Nombre',
          controller: _nombre,
          maxLength: _maxNombre,
        ),
      ],
    ),
  );
}
