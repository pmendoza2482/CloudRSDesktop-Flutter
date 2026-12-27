import 'package:cloudrs_core/auth/auth_controller.dart';
import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/avisos_host.dart';
import 'package:cloudrs_core/ui/dialogo.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api_base.dart';
import '../../data/articulos_repository.dart';
import '../../data/formato.dart';
import '../../data/inventario_fisico_repository.dart';
import '../../ui/catalogo/catalogo_page.dart';
import '../reportes/exportador.dart' show guardarPlantillaInventario;
import '../reportes/xlsx_lector.dart';
import 'importar_excel.dart';
import '../../ui/catalogo/catalogo_ui.dart';
import '../../ui/catalogo/personalizados.dart';
import '../compras/documentos_page.dart' show BuscarArticuloDialog;
import '../shell/permisos_admin.dart';

const _maxRef = 50, _maxDesc = 250, _maxLineas = 10000;

String _fecha(String? v) {
  final t = fechaHoraHn(v);
  return t.isEmpty ? '—' : t;
}

String _num(double? v) => v == null ? '—' : numeroFmt(v);
String _pct(double? v) => v == null ? '—' : '${numeroFmt(v)}%';

/// `InventarioFisicoComponent`: hojas de inventario (conteo, discrepancias, aplicar).
class InventarioFisicoPage extends ConsumerWidget {
  const InventarioFisicoPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(inventarioFisicoRepositoryProvider);
    final auth = ref.watch(authControllerProvider);
    final puedeEditar = auth.tiene(PermisosAdmin.inventarioFisicoEditar);
    final puedeVer = auth.tiene(PermisosAdmin.inventarioFisicoConsultar);
    return CatalogoPage<HojaItem>(
      titulo: 'Inventario físico',
      placeholderBusqueda: 'Referencia, descripción, estado...',
      cargar: (p, f) => puedeVer
          ? repo.hojas(pagina: p, filtro: f)
          : Future.value(Pagina.vacia<HojaItem>()),
      idDe: (i) => i.id,
      columnas: [
        ColumnaCat<HojaItem>(
          titulo: 'Referencia',
          orden: (i) => i.referencia.toLowerCase(),
          celda: (i) => Text(
            i.referencia,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Tk.primario,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        ColumnaCat.texto<HojaItem>(
          'Descripción',
          (i) => i.descripcion ?? '',
          flex: 2,
        ),
        ColumnaCat.texto<HojaItem>('Estado', (i) => i.estado),
        ColumnaCat<HojaItem>(
          titulo: 'Creada',
          orden: (i) => i.creada ?? '',
          celda: (i) => Text(_fecha(i.creada)),
          flex: 2,
        ),
        ColumnaCat<HojaItem>(
          titulo: 'Calculada',
          orden: (i) => i.calculada ?? '',
          celda: (i) => Text(_fecha(i.calculada)),
          flex: 2,
        ),
        ColumnaCat<HojaItem>(
          titulo: 'Cerrada',
          orden: (i) => i.cerrada ?? '',
          celda: (i) => Text(_fecha(i.cerrada)),
          flex: 2,
        ),
        ColumnaCat<HojaItem>(
          titulo: 'Líneas',
          orden: (i) => '${i.lineas}'.padLeft(8, '0'),
          celda: (i) => Text('${i.lineas}'),
        ),
      ],
      textoNuevo: 'Nueva hoja',
      textoPropiedades: 'Propiedades — Inventario físico',
      textoEliminar: 'Eliminar — Inventario físico',
      permisoCrear: PermisosAdmin.inventarioFisicoEditar,
      permisoEditar: PermisosAdmin.inventarioFisicoConsultar,
      nuevo: puedeEditar
          ? (c) => abrirModal(c, const HojaInventarioDialog())
          : null,
      editar: puedeVer
          ? (c, h) => abrirModal(c, HojaInventarioDialog(id: h.id))
          : null,
    );
  }
}

class HojaInventarioDialog extends ConsumerStatefulWidget {
  const HojaInventarioDialog({super.key, this.id});
  final int? id;

  @override
  ConsumerState<HojaInventarioDialog> createState() =>
      _HojaInventarioDialogState();
}

class _HojaInventarioDialogState extends ConsumerState<HojaInventarioDialog> {
  int _hojaId = 0, _version = 0;
  String _estado = 'Abierta';
  String? _creada, _calculada, _cerrada;
  final _ref = TextEditingController(), _desc = TextEditingController();
  final _codigo = TextEditingController();
  List<LineaInv> _lineas = [];
  ResumenInv? _resumen;
  final Map<int, TextEditingController> _cont = {};
  bool _sucia = false, _ocupado = false, _cargandoInicial = false;
  bool _discrepancias = false, _ocultarSin = false, _huboCambios = false;
  String _error = '';
  Map<int, String>? _deptos;
  final Map<int, Map<int, String>> _cats = {};

  bool get _abierta => _estado == 'Abierta';
  bool get _calculadaE => _estado == 'Calculada';
  bool _perm(String p) => ref.read(authControllerProvider).tiene(p);
  bool get _puedeEditar =>
      _abierta && _perm(PermisosAdmin.inventarioFisicoEditar) && !_ocupado;
  int get _pendientes => _lineas.where((l) => l.conteo == null).length;
  bool get _puedeCalcular =>
      _abierta &&
      _perm(PermisosAdmin.inventarioFisicoCalcular) &&
      _lineas.isNotEmpty &&
      _pendientes == 0 &&
      !_ocupado;
  bool get _puedeAplicar =>
      _calculadaE && _perm(PermisosAdmin.inventarioFisicoAplicar) && !_ocupado;

  @override
  void initState() {
    super.initState();
    if (widget.id != null) _abrir(widget.id!);
  }

  @override
  void dispose() {
    _ref.dispose();
    _desc.dispose();
    _codigo.dispose();
    for (final c in _cont.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _aplicarHoja(HojaInv h) {
    _hojaId = h.id;
    _version = h.version;
    _estado = h.estado;
    _creada = h.creada;
    _calculada = h.calculada;
    _cerrada = h.cerrada;
    _ref.text = h.referencia;
    _desc.text = h.descripcion ?? '';
    _lineas = h.lineas;
    _resumen = h.resumen;
    for (final c in _cont.values) {
      c.dispose();
    }
    _cont.clear();
  }

  TextEditingController _ctlDe(LineaInv l) => _cont.putIfAbsent(
    l.articuloId,
    () => TextEditingController(
      text: l.conteo == null
          ? ''
          : (l.conteo == l.conteo!.truncateToDouble()
                ? '${l.conteo!.toInt()}'
                : '${l.conteo}'),
    ),
  );

  Future<void> _abrir(int id) async {
    setState(() {
      _ocupado = true;
      _cargandoInicial = true;
    });
    try {
      final h = await ref.read(inventarioFisicoRepositoryProvider).obtener(id);
      if (!mounted) return;
      setState(() {
        _aplicarHoja(h);
        _discrepancias = !_abierta;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) {
        setState(() {
          _ocupado = false;
          _cargandoInicial = false;
        });
      }
    }
  }

  /// Recarga la hoja del servidor. Devuelve `true` si se recargó.
  Future<bool> _recargar(bool proteger) async {
    if (_hojaId == 0) return false;
    if (proteger && _sucia) {
      final ok = await confirmarDialogo(
        context,
        titulo: 'Descartar cambios',
        mensaje: 'Los cambios locales sin guardar se perderán al recargar la hoja. ¿Desea continuar?',
        confirmar: 'Recargar',
        advertencia: true,
      );
      if (!ok || !mounted) return false;
    }
    setState(() {
      _ocupado = true;
      _error = '';
    });
    try {
      final h = await ref
          .read(inventarioFisicoRepositoryProvider)
          .obtener(_hojaId);
      if (!mounted) return false;
      setState(() {
        _aplicarHoja(h);
        _sucia = false;
        if (!_abierta) _discrepancias = true;
      });
      return true;
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
      return false;
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  /// En 409 muestra el mensaje del servidor y recarga la hoja.
  Future<void> _manejar(ApiException e, bool proteger) async {
    final msg = e.message;
    setState(() => _error = msg);
    if (e.statusCode == 409) {
      if (await _recargar(proteger) && mounted) setState(() => _error = msg);
    }
  }

  String? _validar() {
    final r = _ref.text.trim();
    if (r.isEmpty) return 'La referencia es obligatoria.';
    if (r.length > _maxRef) {
      return 'La referencia no puede exceder $_maxRef caracteres.';
    }
    if (_desc.text.trim().length > _maxDesc) {
      return 'La descripción no puede exceder $_maxDesc caracteres.';
    }
    if (_lineas.length > _maxLineas) {
      return 'La hoja no puede tener más de $_maxLineas líneas.';
    }
    return null;
  }

  Future<bool> _guardarHoja() async {
    if (_ocupado || !_perm(PermisosAdmin.inventarioFisicoEditar) || !_abierta) {
      return false;
    }
    final inv = _validar();
    if (inv != null) {
      setState(() => _error = inv);
      return false;
    }
    setState(() {
      _ocupado = true;
      _error = '';
    });
    try {
      final repo = ref.read(inventarioFisicoRepositoryProvider);
      final ref0 = _ref.text.trim();
      final d = _desc.text.trim().isEmpty ? null : _desc.text.trim();
      final h = _hojaId == 0
          ? await repo.crear(ref0, d, _lineas)
          : await repo.guardar(_hojaId, ref0, d, _version, _lineas);
      if (!mounted) return false;
      setState(() {
        _aplicarHoja(h);
        _sucia = false;
        _huboCambios = true;
      });
      return true;
    } on ApiException catch (e) {
      if (mounted) await _manejar(e, true);
      return false;
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _aceptar() async {
    if (_abierta && !await _guardarHoja()) return;
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _cancelar() async {
    if (_ocupado) return;
    if (!_discrepancias && _sucia) {
      final ok = await confirmarDialogo(
        context,
        titulo: 'Descartar cambios',
        mensaje:
            'Hay cambios sin guardar que se perderán. ¿Desea salir de la hoja?',
        confirmar: 'Salir',
        advertencia: true,
      );
      if (!ok || !mounted) return;
    }
    Navigator.of(context).pop(_huboCambios);
  }

  Future<void> _calcular() async {
    if (!_perm(PermisosAdmin.inventarioFisicoCalcular) ||
        _ocupado ||
        !_abierta) {
      return;
    }
    if (_lineas.isEmpty) {
      setState(() => _error = 'Agregue artículos antes de calcular.');
      return;
    }
    if (_pendientes > 0) {
      setState(
        () => _error =
            'Hay $_pendientes artículo(s) sin conteo. Complete todos los conteos antes de calcular.',
      );
      return;
    }
    final ok = await confirmarDialogo(
      context,
      titulo: 'Calcular inventario',
      mensaje: 'Se compararán los conteos con las existencias actuales. Esta operación todavía no modifica las existencias. ¿Desea continuar?',
    );
    if (!ok || !mounted) return;
    if ((_sucia || _hojaId == 0) && !await _guardarHoja()) return;
    if (!mounted) return;
    await _accion(
      (r) => r.calcular(_hojaId, _version),
      alExito: () {
        _ocultarSin = false;
        _discrepancias = true;
      },
      proteger: true,
    );
  }

  Future<void> _recontar() async {
    if (!_perm(PermisosAdmin.inventarioFisicoEditar) || !_calculadaE) return;
    await _accion(
      (r) => r.recontar(_hojaId, _version),
      alExito: () => _discrepancias = false,
      proteger: false,
    );
  }

  /// Ejecuta una operación de estado (calcular/recontar) y aplica la hoja devuelta.
  Future<void> _accion(
    Future<HojaInv> Function(InventarioFisicoRepository r) op, {
    required VoidCallback alExito,
    required bool proteger,
  }) async {
    if (_ocupado) return;
    setState(() {
      _ocupado = true;
      _error = '';
    });
    try {
      final h = await op(ref.read(inventarioFisicoRepositoryProvider));
      if (!mounted) return;
      setState(() {
        _aplicarHoja(h);
        _sucia = false;
        _huboCambios = true;
        alExito();
      });
    } on ApiException catch (e) {
      if (mounted) await _manejar(e, proteger);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _aplicar() async {
    if (!_puedeAplicar) return;
    final ok = await confirmarDialogo(
      context,
      titulo: 'Aplicar inventario',
      mensaje:
          'Se ajustarán las existencias de los artículos de la hoja ${_ref.text} y quedará cerrada definitivamente. Esta acción no se puede deshacer. ¿Desea continuar?',
      confirmar: 'Aplicar inventario',
      advertencia: true,
    );
    if (!ok || !mounted) return;
    setState(() {
      _ocupado = true;
      _error = '';
    });
    try {
      final h = await ref
          .read(inventarioFisicoRepositoryProvider)
          .aplicar(_hojaId, _version);
      if (!mounted) return;
      setState(() {
        _aplicarHoja(h);
        _huboCambios = true;
      });
      ref
          .read(avisoProvider.notifier)
          .exito('Inventario ${_ref.text} aplicado.');
    } on ApiException catch (e) {
      if (mounted) await _errorAplicar(e);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  /// 409 al aplicar: recarga y ofrece recalcular (nunca aplica sin revisar).
  Future<void> _errorAplicar(ApiException e) async {
    final msg = e.message;
    final st = e.statusCode;
    setState(() => _error = msg);
    if (st != 409) {
      if (st == null || st >= 500 || st == 0) {
        if (await _recargar(false) && mounted) setState(() => _error = msg);
      }
      return;
    }
    final recargada = await _recargar(false);
    if (!mounted) return;
    setState(() => _error = msg);
    if (recargada &&
        _calculadaE &&
        _perm(PermisosAdmin.inventarioFisicoCalcular)) {
      final r = await confirmarDialogo(
        context,
        titulo: 'Recalcular inventario',
        mensaje:
            '$msg\n\nLas existencias pudieron cambiar desde el último cálculo. ¿Desea recalcular para revisar las discrepancias antes de aplicar?',
        confirmar: 'Recalcular',
        advertencia: true,
      );
      if (r && mounted) {
        await _accion(
          (rp) => rp.calcular(_hojaId, _version),
          alExito: () {},
          proteger: false,
        );
      }
    }
  }

  // ---- líneas
  void _conteo(LineaInv l, String v) {
    if (v.trim().isEmpty) {
      l.conteo = null;
    } else {
      final n = double.tryParse(v.trim().replaceAll(',', '.'));
      if (n == null) {
        l.conteo = null;
      } else {
        var x = n;
        if (x < 0) {
          x = 0;
          ref
              .read(avisoProvider.notifier)
              .error('Los conteos no admiten valores negativos.');
          _ctlDe(l).text = '0';
        }
        l.conteo = (x * 100).round() / 100;
      }
    }
    setState(() => _sucia = true);
  }

  Future<void> _agregarPorCodigo([String? dado]) async {
    final aviso = ref.read(avisoProvider.notifier);
    final codigo = (dado ?? _codigo.text).trim();
    if (codigo.isEmpty || !_puedeEditar) return;
    setState(() => _ocupado = true);
    try {
      final a = await ref
          .read(inventarioFisicoRepositoryProvider)
          .articuloPorCodigo(codigo);
      if (!mounted) return;
      if (_lineas.any((l) => l.articuloId == a.id)) {
        aviso.info('El artículo ${a.codigo} ya está en la hoja.');
        return;
      }
      if (_lineas.length >= _maxLineas) {
        aviso.error('La hoja no puede tener más de $_maxLineas líneas.');
        return;
      }
      Map<String, dynamic>? det;
      try {
        det = await ref.read(articulosRepositoryProvider).porId(a.id);
      } on ApiException {
        // El detalle es informativo; la línea se agrega igual.
      }
      if ((det?['tipo'] as num?)?.toInt() == 1) {
        aviso.error(
          'El artículo ${a.codigo} · ${a.descripcion} es un servicio y no controla existencias.',
        );
        return;
      }
      final nombres = await _nombres(
        det?['departamentoId'],
        det?['categoriaId'],
      );
      if (!mounted) return;
      setState(() {
        _lineas = [
          ..._lineas,
          LineaInv(
            articuloId: a.id,
            codigo: a.codigo,
            descripcion: a.descripcion,
            departamento: nombres.$1,
            categoria: nombres.$2,
            localizacion: det?['localizacion'] as String?,
          ),
        ];
        _sucia = true;
        _codigo.clear();
      });
    } on ApiException catch (e) {
      aviso.error(e.message);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<(String?, String?)> _nombres(dynamic dep, dynamic cat) async {
    final d = dep is num ? dep.toInt() : 0;
    final c = cat is num ? cat.toInt() : 0;
    String? nd, nc;
    try {
      final repo = ref.read(articulosRepositoryProvider);
      if (d > 0) {
        _deptos ??= {
          for (final o in await repo.departamentosCombo()) o.id: o.texto,
        };
        nd = _deptos![d];
      }
      if (d > 0 && c > 0) {
        _cats[d] ??= {
          for (final o in await repo.categoriasPorDepartamento(d))
            o.id: o.texto,
        };
        nc = _cats[d]![c];
      }
    } on ApiException {
      // Nombres informativos: se omiten si fallan.
    }
    return (nd, nc);
  }

  bool _importando = false;
  List<ErrorImport> _erroresImport = [];

  Future<void> _plantilla() async {
    try {
      final ruta = await guardarPlantillaInventario();
      ref
          .read(avisoProvider.notifier)
          .exito('Plantilla guardada en Descargas:\n$ruta');
    } catch (e) {
      ref
          .read(avisoProvider.notifier)
          .error('No fue posible guardar la plantilla: $e');
    }
  }

  Future<void> _importar() async {
    if (!_puedeEditar || _importando) return;
    final archivo = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'Excel', extensions: ['xlsx']),
      ],
    );
    if (archivo == null || !mounted) return;
    setState(() {
      _importando = true;
      _erroresImport = [];
      _error = '';
    });
    try {
      final filas = leerXlsx(await archivo.readAsBytes());
      if (filas == null) {
        setState(
          () => _erroresImport = [
            const ErrorImport(
              0,
              null,
              'No fue posible leer el archivo. Use un Excel .xlsx válido.',
            ),
          ],
        );
        return;
      }
      final p = parsearImportacion(filas, {
        for (final l in _lineas) l.codigo.toLowerCase(),
      });
      if (p.errores.isNotEmpty) {
        setState(() => _erroresImport = p.errores);
        return;
      }
      final r = await ref
          .read(inventarioFisicoRepositoryProvider)
          .resolverLineas(p.filas);
      if (!mounted) return;
      if (r.errores.isNotEmpty) {
        setState(() => _erroresImport = r.errores);
        return;
      }
      var nuevas = 0, actualizadas = 0;
      setState(() {
        for (final x in r.lineas) {
          final ex = _lineas
              .where((l) => l.articuloId == x.articuloId)
              .firstOrNull;
          if (ex != null) {
            ex.conteo = x.conteo;
            _cont[ex.articuloId]?.dispose();
            _cont.remove(ex.articuloId);
            actualizadas++;
          } else {
            _lineas = [..._lineas, x];
            nuevas++;
          }
        }
        if (nuevas + actualizadas > 0) _sucia = true;
      });
      if (nuevas + actualizadas > 0) {
        ref
            .read(avisoProvider.notifier)
            .exito(
              '${r.lineas.length} línea(s) importada(s): $nuevas nueva(s), $actualizadas actualizada(s). Guarde para confirmar.',
            );
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _importando = false);
    }
  }

  Future<void> _buscar() async {
    final a = await showDialog<ArticuloItem>(
      context: context,
      builder: (_) => const BuscarArticuloDialog(),
    );
    if (a != null && mounted) await _agregarPorCodigo(a.codigo);
  }

  // ---- UI
  Widget _resumenW() {
    final r = _resumen;
    if (r == null) return const SizedBox.shrink();
    Widget caja(String t, String v, Color c) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        margin: const EdgeInsets.only(right: 10),
        decoration: BoxDecoration(
          border: Border.all(color: Tk.bordeSuave),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t, style: const TextStyle(fontSize: 12, color: Tk.textoSuave)),
            Text(
              v,
              style: TextStyle(fontWeight: FontWeight.w700, color: c),
            ),
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          caja(
            'Esperado',
            '${_num(r.v('cantidadEsperada'))} · ${dineroL(r.v('valorEsperado'))}',
            Tk.texto,
          ),
          caja(
            'Sobrante',
            '${_num(r.v('cantidadSobrante'))} (${_pct(r.v('porcentajeCantidadSobrante'))}) · ${dineroL(r.v('valorSobrante'))} (${_pct(r.v('porcentajeValorSobrante'))})',
            Tk.verde,
          ),
          caja(
            'Faltante',
            '${_num(r.v('cantidadFaltante'))} (${_pct(r.v('porcentajeCantidadFaltante'))}) · ${dineroL(r.v('valorFaltante'))} (${_pct(r.v('porcentajeValorFaltante'))})',
            Tk.peligro,
          ),
        ],
      ),
    );
  }

  Widget _celda(Widget w, {int flex = 1, bool der = false}) => Expanded(
    flex: flex,
    child: Align(
      alignment: der ? Alignment.centerRight : Alignment.centerLeft,
      child: w,
    ),
  );

  Widget _txt(String s, {FontWeight? peso, Color? color}) => Text(
    s,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(fontWeight: peso, color: color),
  );

  Widget _encabezado(List<(String, int, bool)> cols, {double extra = 0}) =>
      Container(
        color: const Color(0xFFF1F3F6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: [
            for (final (t, f, d) in cols)
              _celda(
                Text(
                  t,
                  style: const TextStyle(fontSize: 12.5, color: Tk.textoSuave),
                ),
                flex: f,
                der: d,
              ),
            if (extra > 0) SizedBox(width: extra),
          ],
        ),
      );

  Widget _hoja() {
    final edit = _puedeEditar;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Artículos: ${_lineas.length}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (_pendientes > 0) ...[
              const SizedBox(width: 12),
              Text(
                '$_pendientes pendiente(s) de conteo',
                style: const TextStyle(fontSize: 13, color: Tk.textoSuave),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        if (edit)
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: CampoTexto(
                  etiqueta: 'Código de artículo',
                  controller: _codigo,
                  hint: 'Escanee o escriba un código y presione Enter...',
                  onEnviar: (_) => _agregarPorCodigo(),
                ),
              ),
              IconButton(
                tooltip: 'Buscar artículo',
                icon: const Icon(Icons.search, size: 20),
                onPressed: _buscar,
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: _plantilla,
                child: const Text('Plantilla'),
              ),
              const SizedBox(width: 6),
              OutlinedButton(
                onPressed: _importando ? null : _importar,
                child: Text(_importando ? 'Importando...' : 'Importar Excel'),
              ),
            ],
          ),
        if (_erroresImport.isNotEmpty)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFF8D7DA),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'No se importó el archivo:',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF842029),
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _erroresImport = []),
                      child: const Text('Cerrar'),
                    ),
                  ],
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 120),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final e in _erroresImport)
                          Text(
                            '• $e',
                            style: const TextStyle(color: Color(0xFF842029)),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        if (_lineas.isEmpty)
          const Text(
            'No hay artículos en la hoja. Capture un código o use el botón de búsqueda para comenzar.',
            style: TextStyle(color: Tk.textoSuave),
          )
        else
          Container(
            decoration: BoxDecoration(border: Border.all(color: Tk.bordeSuave)),
            child: Column(
              children: [
                _encabezado(const [
                  ('Código', 2, false),
                  ('Descripción', 3, false),
                  ('Departamento', 2, false),
                  ('Categoría', 2, false),
                  ('Localización', 2, false),
                  ('Conteo', 2, true),
                ], extra: edit ? 44 : 0),
                SizedBox(
                  height: 320,
                  child: ListView.builder(
                    itemCount: _lineas.length,
                    itemBuilder: (_, i) {
                      final l = _lineas[i];
                      return Container(
                        key: ValueKey(l.articuloId),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: const BoxDecoration(
                          border: Border(top: BorderSide(color: Tk.bordeSuave)),
                        ),
                        child: Row(
                          children: [
                            _celda(
                              _txt(l.codigo, peso: FontWeight.w600),
                              flex: 2,
                            ),
                            _celda(_txt(l.descripcion), flex: 3),
                            _celda(_txt(l.departamento ?? ''), flex: 2),
                            _celda(_txt(l.categoria ?? ''), flex: 2),
                            _celda(_txt(l.localizacion ?? ''), flex: 2),
                            Expanded(
                              flex: 2,
                              child: Padding(
                                padding: const EdgeInsets.only(left: 8),
                                child: TextField(
                                  controller: _ctlDe(l),
                                  readOnly: !edit,
                                  textAlign: TextAlign.right,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  decoration: const InputDecoration(
                                    isDense: true,
                                  ),
                                  onChanged: (v) => _conteo(l, v),
                                ),
                              ),
                            ),
                            if (edit)
                              SizedBox(
                                width: 44,
                                child: IconButton(
                                  tooltip: 'Quitar línea',
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                    color: Tk.peligro,
                                  ),
                                  onPressed: () => setState(() {
                                    _lineas = [..._lineas]..remove(l);
                                    _cont.remove(l.articuloId)?.dispose();
                                    _sucia = true;
                                  }),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text(
            'Cuando todos los artículos hayan sido contados presione el botón Calcular para determinar discrepancias en las cantidades.',
            style: TextStyle(fontSize: 12.5, color: Tk.textoSuave),
          ),
        ),
      ],
    );
  }

  Widget _discrepanciasW() {
    final visibles = _ocultarSin
        ? _lineas.where((l) => (l.delta ?? 0) != 0).toList()
        : _lineas;
    Color color(LineaInv l) => (l.delta ?? 0) > 0
        ? Tk.verde
        : ((l.delta ?? 0) < 0 ? Tk.peligro : Tk.texto);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _resumenW(),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          children: [
            const Text(
              'Discrepancias',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            CasillaForm(
              'Ocultar artículos sin discrepancias',
              valor: _ocultarSin,
              onCambio: (v) => setState(() => _ocultarSin = v),
            ),
            Text(
              '${_lineas.length} línea(s)${_ocultarSin ? ' · ${visibles.length} visible(s)' : ''}',
              style: const TextStyle(fontSize: 13, color: Tk.textoSuave),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(border: Border.all(color: Tk.bordeSuave)),
          child: Column(
            children: [
              _encabezado(const [
                ('Código', 2, false),
                ('Descripción', 4, false),
                ('Contado', 2, true),
                ('Esperado', 2, true),
                ('Diferencia', 2, true),
                ('% Diferencia', 2, true),
              ]),
              if (visibles.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(18),
                  child: Text(
                    'No hay líneas con discrepancia',
                    style: TextStyle(color: Tk.textoSuave),
                  ),
                )
              else
                SizedBox(
                  height: 300,
                  child: ListView.builder(
                    itemCount: visibles.length,
                    itemBuilder: (_, i) {
                      final l = visibles[i];
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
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
                            _celda(
                              _txt(l.codigo, peso: FontWeight.w600),
                              flex: 2,
                            ),
                            _celda(_txt(l.descripcion), flex: 4),
                            _celda(_txt(_num(l.conteo)), flex: 2, der: true),
                            _celda(_txt(_num(l.esperado)), flex: 2, der: true),
                            _celda(
                              _txt(_num(l.delta), color: color(l)),
                              flex: 2,
                              der: true,
                            ),
                            _celda(
                              _txt(_pct(l.porcentajeDelta), color: color(l)),
                              flex: 2,
                              der: true,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final lectura = !_puedeEditar;
    final titulo = _ref.text.isEmpty ? 'Nueva hoja' : _ref.text;
    return AppDialog(
      titulo: 'Inventario físico — $titulo ($_estado)',
      ancho: 1100,
      onCerrar: _cancelar,
      footer: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          BtnSecundario(
            _abierta ? 'Cancelar' : 'Cerrar',
            onPressed: _ocupado ? null : _cancelar,
          ),
          if (!_discrepancias &&
              _abierta &&
              _perm(PermisosAdmin.inventarioFisicoEditar)) ...[
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: _puedeCalcular ? _calcular : null,
              child: const Text('Calcular'),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _ocupado ? null : _aceptar,
              child: const Text('Aceptar'),
            ),
          ],
          if (_discrepancias && _calculadaE) ...[
            if (_perm(PermisosAdmin.inventarioFisicoEditar)) ...[
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: _ocupado ? null : _recontar,
                child: const Text('Volver a contar'),
              ),
            ],
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _puedeAplicar ? _aplicar : null,
              child: const Text('Aplicar inventario'),
            ),
          ],
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_error.isNotEmpty) AlertaCat(_error),
          if (_cargandoInicial)
            const Text(
              'Cargando hoja...',
              style: TextStyle(color: Tk.textoSuave),
            ),
          SeccionForm(
            'General',
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: CampoTexto(
                        etiqueta: 'Referencia',
                        controller: _ref,
                        requerido: true,
                        maxLength: _maxRef,
                        soloLectura: lectura,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: CampoLectura('Estado', _estado)),
                    const SizedBox(width: 12),
                    Expanded(child: CampoLectura('Creada', _fecha(_creada))),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: CampoTexto(
                        etiqueta: 'Descripción',
                        controller: _desc,
                        maxLength: _maxDesc,
                        soloLectura: lectura,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: CampoLectura('Calculada', _fecha(_calculada)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: CampoLectura('Cerrada', _fecha(_cerrada))),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (!_cargandoInicial) _discrepancias ? _discrepanciasW() : _hoja(),
        ],
      ),
    );
  }
}
