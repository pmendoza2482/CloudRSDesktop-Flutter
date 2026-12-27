import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api_base.dart';
import '../../data/articulos_repository.dart';
import '../../data/catalogos_repository.dart';
import '../../data/formato.dart';
import '../../data/reportes_repository.dart';
import '../../ui/admin_ui.dart';
import '../../ui/catalogo/catalogo_ui.dart';
import '../tickets/ticket_dialog.dart';
import 'reporte_modelo.dart';

typedef _Mapa = Map<String, dynamic>;

_Mapa _m(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<_Mapa> _l(dynamic v) =>
    (v is List ? v : const []).whereType<Map>().map(_m).toList();

String _money(dynamic v) => v == null ? '—' : dineroL(numeroDe(v));
String _num(dynamic v) => v == null ? '—' : numeroFmt(numeroDe(v));
String _pct(dynamic v) {
  final n = numeroDe(v);
  return n == null
      ? 'No comparable'
      : '${n >= 0 ? '+' : ''}${n.toStringAsFixed(1)}%';
}

String _pp(dynamic v) {
  final n = numeroDe(v);
  return n == null
      ? 'No comparable'
      : '${n >= 0 ? '+' : ''}${n.toStringAsFixed(1)} pp';
}

String _margen(dynamic v) {
  final n = numeroDe(v);
  return n == null ? '—' : '${n.toStringAsFixed(1)}%';
}

enum _Rango { hoy, siete, treinta, mes, personalizado }

class _Opc {
  const _Opc(this.valor, this.texto);
  final String valor, texto;
}

/// `VentasDashboardComponent`: análisis de ventas con gráfico, departamentos y detalle.
class AnalisisVentasPage extends ConsumerStatefulWidget {
  const AnalisisVentasPage({super.key});

  @override
  ConsumerState<AnalisisVentasPage> createState() => _AnalisisState();
}

class _AnalisisState extends ConsumerState<AnalisisVentasPage> {
  static const _ayuda =
      'Venta neta: ventas menos devoluciones, sobre el precio registrado. La utilidad mostrada no equivale a utilidad fiscal sin impuestos.';

  _Rango _rango = _Rango.mes;
  String _desde = '', _hasta = '', _filtroError = '';
  String _dep = 'todos', _tipo = 'Todos', _gran = 'Dia';
  String _terminal = '';
  bool _utilidad = false;
  List<_Opc> _deps = [], _terminales = [];

  _Mapa? _aplicado;
  _Mapa? _dash;
  bool _cargandoDash = false, _cargandoDet = false;
  String _errDash = '', _errDet = '';
  DateTime? _actualizado;
  int _solDash = 0, _solDet = 0;

  _Mapa? _det;
  int _detPagina = 1;
  ({String desde, String hasta})? _detRango;
  int? _hover;

  @override
  void initState() {
    super.initState();
    _aplicarRango(_Rango.mes);
    _catalogos();
    _aplicar();
  }

  void _aplicarRango(_Rango r) {
    _rango = r;
    final h = DateTime.now();
    final fin = DateTime(h.year, h.month, h.day);
    DateTime ini = fin;
    switch (r) {
      case _Rango.siete:
        ini = DateTime(fin.year, fin.month, fin.day - 6);
      case _Rango.treinta:
        ini = DateTime(fin.year, fin.month, fin.day - 29);
      case _Rango.mes:
        ini = DateTime(fin.year, fin.month, 1);
      case _Rango.personalizado:
        return;
      case _Rango.hoy:
        break;
    }
    _desde = ymd(ini);
    _hasta = ymd(fin);
  }

  Future<void> _catalogos() async {
    try {
      final d = await ref
          .read(articulosRepositoryProvider)
          .departamentosCombo();
      if (mounted) {
        setState(() => _deps = [for (final x in d) _Opc('${x.id}', x.texto)]);
      }
    } catch (_) {}
    try {
      final cat = ref.read(catalogosRepositoryProvider);
      final out = <_Opc>[];
      var p = 1, paginas = 1;
      do {
        final r = await cat.terminales(pagina: p, tamano: 25);
        out.addAll([
          for (final t in r.items)
            _Opc(
              '${t.id}',
              'Terminal ${t.numero}${t.descripcion.isEmpty ? '' : ' - ${t.descripcion}'}',
            ),
        ]);
        paginas = r.totalPaginas;
        p++;
      } while (p <= paginas);
      if (mounted) setState(() => _terminales = out);
    } catch (_) {}
  }

  _Mapa? _construir() {
    String? e;
    if (_desde.isEmpty || _hasta.isEmpty) {
      e = 'Seleccione un rango de fechas válido.';
    } else if (_desde.compareTo(_hasta) > 0) {
      e = 'La fecha inicial no puede ser posterior a la final.';
    } else {
      final d1 = DateTime.tryParse(_desde), d2 = DateTime.tryParse(_hasta);
      if (d1 != null && d2 != null && d2.difference(d1).inDays + 1 > 366) {
        e = 'El rango no puede superar 366 días.';
      }
    }
    setState(() => _filtroError = e ?? '');
    if (e != null) return null;
    return {
      'fechaDesde': _desde,
      'fechaHasta': _hasta,
      'departamentoId': _dep == 'todos' || _dep == 'sin'
          ? null
          : int.tryParse(_dep),
      'soloSinDepartamento': _dep == 'sin',
      'terminalId': _terminal.isEmpty ? null : int.tryParse(_terminal),
      'tipoMovimiento': _tipo,
      'granularidad': _gran,
      'topDepartamentos': 10,
    };
  }

  void _aplicar() {
    final r = _construir();
    if (r == null) return;
    _aplicado = r;
    _detRango = null;
    _detPagina = 1;
    _cargarDash();
    _cargarDet();
  }

  void _limpiar() {
    setState(() {
      _dep = 'todos';
      _terminal = '';
      _tipo = 'Todos';
      _gran = 'Dia';
      _aplicarRango(_Rango.mes);
    });
    _aplicar();
  }

  Future<void> _cargarDash() async {
    final a = _aplicado;
    if (a == null) return;
    final id = ++_solDash;
    setState(() {
      _cargandoDash = true;
      _errDash = '';
    });
    try {
      final d = await ref.read(reportesRepositoryProvider).ventasDashboard(a);
      if (!mounted || id != _solDash) return;
      setState(() {
        _dash = d;
        _actualizado = DateTime.now();
        _hover = null;
      });
    } on ApiException catch (e) {
      if (!mounted || id != _solDash) return;
      setState(() {
        _dash = null;
        _errDash = e.message;
      });
    } finally {
      if (mounted && id == _solDash) setState(() => _cargandoDash = false);
    }
  }

  Future<void> _cargarDet() async {
    final a = _aplicado;
    if (a == null) return;
    final id = ++_solDet;
    setState(() {
      _cargandoDet = true;
      _errDet = '';
    });
    try {
      final d = await ref.read(reportesRepositoryProvider).ventasDashboard({
        ...a,
        'fechaDesde': _detRango?.desde ?? a['fechaDesde'],
        'fechaHasta': _detRango?.hasta ?? a['fechaHasta'],
        'pageNumber': _detPagina,
        'pageSize': 25,
      }, detalle: true);
      if (!mounted || id != _solDet) return;
      setState(() => _det = d);
    } on ApiException catch (e) {
      if (!mounted || id != _solDet) return;
      setState(() {
        _det = null;
        _errDet = e.message;
      });
    } finally {
      if (mounted && id == _solDet) setState(() => _cargandoDet = false);
    }
  }

  void _actualizar() {
    _detPagina = 1;
    _cargarDash();
    _cargarDet();
  }

  void _cambiarGran(String g) {
    if (_gran == g) return;
    setState(() => _gran = g);
    if (_aplicado == null) return;
    _aplicado = {..._aplicado!, 'granularidad': g};
    _cargarDash();
  }

  String _nombreDep(String k) => k == 'sin'
      ? 'Sin departamento'
      : (_deps.where((d) => d.valor == k).firstOrNull?.texto ??
            'Departamento #$k');

  String _nombreTer(String id) =>
      _terminales.where((t) => t.valor == id).firstOrNull?.texto ??
      'Terminal #$id';

  String _textoPunto(_Mapa p) {
    final d = '${p['desde'] ?? ''}', h = '${p['hasta'] ?? ''}';
    return d == h ? d : '$d al $h';
  }

  double _valor(_Mapa p) =>
      numeroDe(
        _m(p['valores'])[_utilidad
            ? 'utilidadSobrePrecioRegistrado'
            : 'ventaNeta'],
      ) ??
      0;

  // ---------------------------------------------------------------- UI
  @override
  Widget build(BuildContext context) {
    final d = _dash;
    return VeloCarga(
      cargando: _cargandoDash,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Análisis de ventas',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 17,
                        ),
                      ),
                      Text(
                        '${_aplicado == null ? '' : '${_aplicado!['fechaDesde']} a ${_aplicado!['fechaHasta']}'}'
                        '${_actualizado == null ? '' : ' · Actualizado ${fechaHoraPlana(_actualizado)}'}'
                        '${d?['periodoActualEnCurso'] == true ? ' · Periodo en curso' : ''}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Tk.textoSuave,
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton(
                  onPressed: _cargandoDash ? null : _actualizar,
                  child: const Text('Actualizar'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _filtros(),
            if (_errDash.isNotEmpty && !_cargandoDash)
              AlertaCat(_errDash, accion: _actualizar),
            if (!_cargandoDash && d != null) ..._dashboard(d),
            if (!_cargandoDash && d == null && _errDash.isEmpty)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('Sin datos para mostrar.'),
              ),
            const SizedBox(height: 12),
            _detalle(),
          ],
        ),
      ),
    );
  }

  Widget _chip(String t, bool activo, VoidCallback f) => Padding(
    padding: const EdgeInsets.only(right: 4),
    child: activo
        ? FilledButton(onPressed: f, child: Text(t))
        : OutlinedButton(onPressed: f, child: Text(t)),
  );

  Widget _combo(
    String et,
    String valor,
    List<_Opc> ops,
    ValueChanged<String> on, {
    List<_Opc> fijas = const [],
  }) {
    final todas = [...fijas, ...ops];
    return SizedBox(
      width: 190,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          EtiquetaCampo(et),
          DropdownButtonFormField<String>(
            key: ValueKey('$et-$valor-${ops.length}'),
            initialValue: todas.any((o) => o.valor == valor)
                ? valor
                : fijas.first.valor,
            isExpanded: true,
            decoration: const InputDecoration(isDense: true),
            items: [
              for (final o in todas)
                DropdownMenuItem(
                  value: o.valor,
                  child: Text(o.texto, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) => on(v ?? valor),
          ),
        ],
      ),
    );
  }

  Widget _fecha(String et, String v, ValueChanged<String> on) => SizedBox(
    width: 150,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        EtiquetaCampo(et),
        OutlinedButton(
          onPressed: () async {
            final f = await showDatePicker(
              context: context,
              initialDate: DateTime.tryParse(v) ?? DateTime.now(),
              firstDate: DateTime(2000),
              lastDate: DateTime(2200),
            );
            if (f != null) on(ymd(f));
          },
          child: Text(v.isEmpty ? 'aaaa-mm-dd' : v),
        ),
      ],
    ),
  );

  Widget _filtros() {
    final chips = <(String, VoidCallback)>[
      if (_dep != 'todos')
        (
          'Departamento: ${_nombreDep(_dep)}',
          () {
            setState(() => _dep = 'todos');
            _aplicar();
          },
        ),
      if (_terminal.isNotEmpty)
        (
          _nombreTer(_terminal),
          () {
            setState(() => _terminal = '');
            _aplicar();
          },
        ),
      if (_tipo != 'Todos')
        (
          'Tipo: $_tipo',
          () {
            setState(() => _tipo = 'Todos');
            _aplicar();
          },
        ),
    ];
    return Container(
      padding: const EdgeInsets.all(10),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        border: Border.all(color: Tk.bordeSuave),
        borderRadius: BorderRadius.circular(6),
        color: Colors.white,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            runSpacing: 4,
            children: [
              _chip('Hoy', _rango == _Rango.hoy, () {
                setState(() => _aplicarRango(_Rango.hoy));
                _aplicar();
              }),
              _chip('Últimos 7 días', _rango == _Rango.siete, () {
                setState(() => _aplicarRango(_Rango.siete));
                _aplicar();
              }),
              _chip('Últimos 30 días', _rango == _Rango.treinta, () {
                setState(() => _aplicarRango(_Rango.treinta));
                _aplicar();
              }),
              _chip('Este mes', _rango == _Rango.mes, () {
                setState(() => _aplicarRango(_Rango.mes));
                _aplicar();
              }),
              _chip(
                'Personalizado',
                _rango == _Rango.personalizado,
                () => setState(() => _rango = _Rango.personalizado),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              _fecha(
                'Desde',
                _desde,
                (v) => setState(() {
                  _desde = v;
                  _rango = _Rango.personalizado;
                }),
              ),
              _fecha(
                'Hasta',
                _hasta,
                (v) => setState(() {
                  _hasta = v;
                  _rango = _Rango.personalizado;
                }),
              ),
              _combo(
                'Departamento',
                _dep,
                _deps,
                (v) => setState(() => _dep = v),
                fijas: const [
                  _Opc('todos', 'Todos'),
                  _Opc('sin', 'Sin departamento'),
                ],
              ),
              _combo(
                'Terminal',
                _terminal,
                _terminales,
                (v) => setState(() => _terminal = v),
                fijas: const [_Opc('', 'Todas')],
              ),
              _combo(
                'Tipo',
                _tipo,
                const [],
                (v) => setState(() => _tipo = v),
                fijas: const [
                  _Opc('Todos', 'Todos'),
                  _Opc('Ventas', 'Ventas'),
                  _Opc('Devoluciones', 'Devoluciones'),
                ],
              ),
              FilledButton(onPressed: _aplicar, child: const Text('Aplicar')),
              OutlinedButton(onPressed: _limpiar, child: const Text('Limpiar')),
            ],
          ),
          if (_filtroError.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                _filtroError,
                style: const TextStyle(fontSize: 12.5, color: Tk.peligro),
              ),
            ),
          if (chips.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 6,
                children: [
                  for (final c in chips)
                    InputChip(
                      label: Text(c.$1, style: const TextStyle(fontSize: 12)),
                      onDeleted: c.$2,
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _tarjeta(
    String et,
    String v,
    String variacion,
    double? signo, {
    String? ayuda,
  }) => Container(
    width: 200,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      border: Border.all(color: Tk.bordeSuave),
      borderRadius: BorderRadius.circular(6),
      color: Colors.white,
    ),
    child: Tooltip(
      message: ayuda ?? '',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(et, style: const TextStyle(fontSize: 12, color: Tk.textoSuave)),
          const SizedBox(height: 2),
          Text(
            v,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
          ),
          Text(
            variacion,
            style: TextStyle(
              fontSize: 12.5,
              color: (signo ?? 0) > 0
                  ? Tk.verde
                  : ((signo ?? 0) < 0 ? Tk.peligro : Tk.textoSuave),
            ),
          ),
        ],
      ),
    ),
  );

  List<Widget> _dashboard(_Mapa d) {
    final a = _m(d['actual']);
    final v = _m(d['variaciones']);
    final serie = _l(d['serieActual']);
    final ant = _l(d['serieAnterior']);
    final deps = _l(d['departamentos']);
    final maxDep = deps
        .map((x) => numeroDe(_m(x['valores'])['ventaNeta']) ?? 0)
        .where((x) => x > 0)
        .fold<double>(0, (p, e) => e > p ? e : p);
    final pa = _m(d['periodoAnterior']);
    final tip = _hover != null && _hover! < serie.length ? _hover : null;
    return [
      Wrap(
        spacing: 12,
        runSpacing: 10,
        children: [
          _tarjeta(
            'Venta neta',
            _money(a['ventaNeta']),
            _pct(v['ventaNetaPorcentaje']),
            numeroDe(v['ventaNetaPorcentaje']),
            ayuda: _ayuda,
          ),
          _tarjeta(
            'Utilidad s/precio registrado',
            _money(a['utilidadSobrePrecioRegistrado']),
            _pct(v['utilidadPorcentaje']),
            numeroDe(v['utilidadPorcentaje']),
            ayuda: 'Venta neta menos costo total, sobre precio registrado',
          ),
          _tarjeta(
            'Margen s/precio registrado',
            _margen(a['margenSobrePrecioRegistrado']),
            _pp(v['margenPuntosPorcentuales']),
            numeroDe(v['margenPuntosPorcentuales']),
          ),
          _tarjeta(
            'Tickets de venta',
            _num(a['ticketsVenta']),
            _pct(v['ticketsVentaPorcentaje']),
            numeroDe(v['ticketsVentaPorcentaje']),
          ),
          _tarjeta(
            'Ticket promedio',
            _money(a['ticketPromedio']),
            _pct(v['ticketPromedioPorcentaje']),
            numeroDe(v['ticketPromedioPorcentaje']),
          ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Wrap(
          spacing: 18,
          children: [
            Text('Impuestos: ${_money(a['impuestoSobreVentas'])}'),
            Text('Devoluciones: ${_money(a['devoluciones'])}'),
            Text('Transacciones: ${_num(a['transacciones'])}'),
            Text(
              'Periodo anterior: ${pa['desde'] ?? ''} a ${pa['hasta'] ?? ''}',
              style: const TextStyle(color: Tk.textoSuave),
            ),
          ],
        ),
      ),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(color: Tk.bordeSuave),
                borderRadius: BorderRadius.circular(6),
                color: Colors.white,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _chip(
                        'Venta neta',
                        !_utilidad,
                        () => setState(() => _utilidad = false),
                      ),
                      _chip(
                        'Utilidad',
                        _utilidad,
                        () => setState(() => _utilidad = true),
                      ),
                      const Spacer(),
                      _chip('Día', _gran == 'Dia', () => _cambiarGran('Dia')),
                      _chip(
                        'Semana',
                        _gran == 'Semana',
                        () => _cambiarGran('Semana'),
                      ),
                      _chip('Mes', _gran == 'Mes', () => _cambiarGran('Mes')),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 260,
                    child: LayoutBuilder(
                      builder: (_, bc) {
                        final actual = [for (final p in serie) _valor(p)];
                        final previo = [for (final p in ant) _valor(p)];
                        int cercano(double dx) {
                          if (actual.length <= 1) return 0;
                          final w = bc.maxWidth - 24;
                          final i = ((dx - 12) / w * (actual.length - 1))
                              .round();
                          return i.clamp(0, actual.length - 1);
                        }

                        return MouseRegion(
                          onHover: (e) {
                            if (actual.isEmpty) return;
                            final i = cercano(e.localPosition.dx);
                            if (i != _hover) setState(() => _hover = i);
                          },
                          onExit: (_) => setState(() => _hover = null),
                          child: GestureDetector(
                            onTapUp: (e) {
                              if (actual.isEmpty) return;
                              final p = serie[cercano(e.localPosition.dx)];
                              setState(() {
                                _detRango = (
                                  desde: '${p['desde']}',
                                  hasta: '${p['hasta']}',
                                );
                                _detPagina = 1;
                              });
                              _cargarDet();
                            },
                            child: CustomPaint(
                              size: Size(bc.maxWidth, 260),
                              painter: _PintorSerie(actual, previo, _hover),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  if (tip != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Actual: ${_textoPunto(serie[tip])} — ${_money(_valor(serie[tip]))}'
                        '${tip < ant.length ? '\nAnterior: ${_textoPunto(ant[tip])} — ${_money(_valor(ant[tip]))}' : ''}'
                        '\nClic para ver el detalle del periodo',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text(
                      '● Periodo actual   ● Periodo anterior (misma duración)',
                      style: TextStyle(fontSize: 12, color: Tk.textoSuave),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(color: Tk.bordeSuave),
                borderRadius: BorderRadius.circular(6),
                color: Colors.white,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Ventas por departamento',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  if (deps.isEmpty)
                    const Text(
                      'Sin datos en el periodo.',
                      style: TextStyle(color: Tk.textoSuave),
                    ),
                  for (final dep in deps)
                    () {
                      final venta =
                          numeroDe(_m(dep['valores'])['ventaNeta']) ?? 0;
                      final otros = dep['esOtros'] == true;
                      final ancho = venta <= 0
                          ? 0.02
                          : (venta / (maxDep > 0 ? maxDep : 1)).clamp(
                              0.02,
                              1.0,
                            );
                      return InkWell(
                        onTap: otros
                            ? null
                            : () {
                                final id = dep['departamentoId'];
                                setState(
                                  () => _dep = id == null ? 'sin' : '$id',
                                );
                                _aplicar();
                              },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${dep['departamento'] ?? ''}',
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: otros ? Tk.textoSuave : null,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    _money(venta),
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(3),
                                child: LinearProgressIndicator(
                                  value: ancho.toDouble(),
                                  minHeight: 6,
                                  backgroundColor: const Color(0xFFE9EDF3),
                                  color: venta < 0
                                      ? Tk.peligro
                                      : (otros ? Tk.textoSuave : Tk.primario),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }(),
                ],
              ),
            ),
          ),
        ],
      ),
    ];
  }

  Widget _detalle() {
    final det = _det;
    final items = _l(det?['items']);
    final tot = _m(det?['totales']);
    const cols = [
      ('Fecha', 2, false),
      ('Transacción', 2, true),
      ('Código', 2, false),
      ('Descripción', 4, false),
      ('Departamento', 2, false),
      ('Cantidad', 2, true),
      ('Venta neta', 2, true),
      ('Impuesto', 2, true),
      ('Costo total', 2, true),
      ('Utilidad', 2, true),
    ];
    Widget fila(
      List<String> c, {
      Color? fondo,
      bool negrita = false,
      int? tx,
    }) => Container(
      color: fondo,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      child: Row(
        children: [
          for (var i = 0; i < cols.length; i++)
            Expanded(
              flex: cols[i].$2,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: InkWell(
                  onTap: i == 1 && tx != null && tx > 0
                      ? () => TicketDialog.mostrarTransaccion(context, tx)
                      : null,
                  child: Text(
                    c[i],
                    overflow: TextOverflow.ellipsis,
                    textAlign: cols[i].$3 ? TextAlign.right : TextAlign.left,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: negrita ? FontWeight.w700 : null,
                      color: i == 1 && tx != null && tx > 0
                          ? Tk.primario
                          : null,
                      decoration: i == 1 && tx != null && tx > 0
                          ? TextDecoration.underline
                          : null,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    final paginas = entero(det?['totalPages'], 1);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: Tk.bordeSuave),
        borderRadius: BorderRadius.circular(6),
        color: Colors.white,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Detalle de líneas',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 12),
              if (_detRango != null)
                InputChip(
                  label: Text(
                    'Detalle de ${_detRango!.desde == _detRango!.hasta ? _detRango!.desde : '${_detRango!.desde} al ${_detRango!.hasta}'}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  onDeleted: () {
                    setState(() {
                      _detRango = null;
                      _detPagina = 1;
                    });
                    _cargarDet();
                  },
                ),
            ],
          ),
          if (_detRango != null)
            Text(
              'Las tarjetas muestran el periodo general: ${_aplicado?['fechaDesde']} a ${_aplicado?['fechaHasta']}.',
              style: const TextStyle(fontSize: 12, color: Tk.textoSuave),
            ),
          const SizedBox(height: 6),
          if (_errDet.isNotEmpty && !_cargandoDet)
            AlertaCat(_errDet, accion: _cargarDet),
          if (_cargandoDet)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Cargando detalle...',
                style: TextStyle(color: Tk.textoSuave),
              ),
            ),
          if (!_cargandoDet && det != null) ...[
            fila(
              [for (final c in cols) c.$1],
              fondo: const Color(0xFFF1F3F6),
              negrita: true,
            ),
            if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(14),
                child: Center(
                  child: Text(
                    'Sin líneas en el periodo.',
                    style: TextStyle(color: Tk.textoSuave),
                  ),
                ),
              ),
            for (var i = 0; i < items.length; i++)
              fila(
                [
                  fechaHoraHn(items[i]['fechaTransaccion']),
                  '${items[i]['transaccionId'] ?? ''}',
                  '${items[i]['codigo'] ?? ''}',
                  '${items[i]['descripcion'] ?? ''}',
                  '${items[i]['departamento'] ?? ''}',
                  _num(items[i]['cantidad']),
                  _money(items[i]['ventaNeta']),
                  _money(items[i]['impuestoSobreVentas']),
                  _money(items[i]['costoTotal']),
                  _money(items[i]['utilidadSobrePrecioRegistrado']),
                ],
                fondo: i.isOdd ? Tk.filaPar : null,
                tx: entero(items[i]['transaccionId']),
              ),
            if (det['totales'] != null)
              fila(
                [
                  'Totales (conjunto filtrado)',
                  '',
                  '',
                  '',
                  '',
                  _num(tot['cantidadNeta']),
                  _money(tot['ventaNeta']),
                  _money(tot['impuestoSobreVentas']),
                  _money(tot['costoTotal']),
                  _money(tot['utilidadSobrePrecioRegistrado']),
                ],
                fondo: const Color(0xFFF1F3F6),
                negrita: true,
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  '${entero(det['totalItems'])} líneas · Página ${entero(det['currentPage'], 1)} de ${paginas < 1 ? 1 : paginas}',
                  style: const TextStyle(fontSize: 12.5, color: Tk.textoSuave),
                ),
                const Spacer(),
                OutlinedButton(
                  onPressed: _detPagina <= 1
                      ? null
                      : () {
                          _detPagina--;
                          _cargarDet();
                        },
                  child: const Text('Anterior'),
                ),
                const SizedBox(width: 6),
                OutlinedButton(
                  onPressed: _detPagina >= (paginas < 1 ? 1 : paginas)
                      ? null
                      : () {
                          _detPagina++;
                          _cargarDet();
                        },
                  child: const Text('Siguiente'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Línea del periodo actual (con área) y del anterior; el punto bajo el cursor se resalta.
class _PintorSerie extends CustomPainter {
  _PintorSerie(this.actual, this.previo, this.hover);
  final List<double> actual, previo;
  final int? hover;

  static const _padX = 12.0, _padT = 16.0, _padB = 28.0;

  @override
  void paint(Canvas canvas, Size size) {
    final todos = [...actual, ...previo];
    if (todos.isEmpty) return;
    var min = todos.fold<double>(0, (p, e) => e < p ? e : p);
    var max = todos.fold<double>(0, (p, e) => e > p ? e : p);
    if (min == max) {
      min -= 1;
      max += 1;
    }
    final h = size.height - _padT - _padB;
    final w = size.width - 2 * _padX;
    double y(double v) => _padT + h - ((v - min) / (max - min)) * h;
    double x(int i, int n) => n <= 1 ? _padX + w / 2 : _padX + i / (n - 1) * w;

    canvas.drawLine(
      Offset(_padX, y(0)),
      Offset(size.width - _padX, y(0)),
      Paint()
        ..color = Tk.bordeSuave
        ..strokeWidth = 1,
    );
    Path linea(List<double> s, int n) {
      final p = Path();
      for (var i = 0; i < s.length; i++) {
        final o = Offset(x(i, n), y(s[i]));
        i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
      }
      return p;
    }

    final n = actual.isNotEmpty ? actual.length : previo.length;
    if (previo.isNotEmpty) {
      canvas.drawPath(
        linea(previo, n),
        Paint()
          ..color = Tk.textoSuave.withValues(alpha: .7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
    if (actual.isNotEmpty) {
      final p = linea(actual, n);
      final area = Path.from(p)
        ..lineTo(x(actual.length - 1, n), y(0))
        ..lineTo(x(0, n), y(0))
        ..close();
      canvas.drawPath(
        area,
        Paint()..color = Tk.primario.withValues(alpha: .12),
      );
      canvas.drawPath(
        p,
        Paint()
          ..color = Tk.primario
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      for (var i = 0; i < actual.length; i++) {
        canvas.drawCircle(
          Offset(x(i, n), y(actual[i])),
          i == hover ? 5 : 3,
          Paint()..color = Tk.primario,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_PintorSerie o) =>
      o.hover != hover || o.actual != actual || o.previo != previo;
}
