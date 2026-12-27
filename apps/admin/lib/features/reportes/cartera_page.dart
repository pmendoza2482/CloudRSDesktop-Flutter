import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/dialogo.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../../data/api_base.dart';
import '../../data/formato.dart';
import '../../data/reportes_repository.dart';
import '../../ui/admin_ui.dart';
import '../../ui/catalogo/catalogo_ui.dart';
import '../tickets/ticket_dialog.dart';
import 'exportador.dart';
import 'reporte_modelo.dart';

Widget _tarjeta(String et, String v, {Color? color, double ancho = 160}) =>
    Container(
      width: ancho,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        border: Border.all(color: Tk.bordeSuave),
        borderRadius: BorderRadius.circular(6),
        color: Colors.white,
      ),
      child: Column(
        children: [
          Text(et, style: const TextStyle(fontSize: 12, color: Tk.textoSuave)),
          Text(
            v,
            style: TextStyle(fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );

/// Tabla simple de filas de texto (+ widget de acciones opcional al final de cada fila).
class _TablaRep extends StatelessWidget {
  const _TablaRep({
    required this.columnas,
    required this.filas,
    required this.vacio,
    this.acciones,
    this.anchoAcciones = 0,
  });
  final List<ColRep> columnas;
  final List<List<String>> filas;
  final String vacio;
  final Widget Function(int i)? acciones;
  final double anchoAcciones;

  @override
  Widget build(BuildContext context) {
    Widget celda(ColRep c, String s, {Color? color, FontWeight? peso}) =>
        Expanded(
          flex: c.derecha ? 2 : 3,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              s,
              overflow: TextOverflow.ellipsis,
              textAlign: c.derecha ? TextAlign.right : TextAlign.left,
              style: TextStyle(fontSize: 13, color: color, fontWeight: peso),
            ),
          ),
        );
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: Tk.bordeSuave),
        color: Colors.white,
      ),
      child: Column(
        children: [
          Container(
            color: const Color(0xFFF1F3F6),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                for (final c in columnas)
                  celda(c, c.label, peso: FontWeight.w600),
                if (anchoAcciones > 0) SizedBox(width: anchoAcciones),
              ],
            ),
          ),
          Expanded(
            child: filas.isEmpty
                ? Center(
                    child: Text(
                      vacio,
                      style: const TextStyle(color: Tk.textoSuave),
                    ),
                  )
                : ListView.builder(
                    itemCount: filas.length,
                    itemBuilder: (_, i) => Container(
                      color: i.isOdd ? Tk.filaPar : Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      child: Row(
                        children: [
                          for (var k = 0; k < columnas.length; k++)
                            celda(columnas[k], filas[i][k]),
                          if (anchoAcciones > 0)
                            SizedBox(
                              width: anchoAcciones,
                              child: acciones?.call(i),
                            ),
                        ],
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

Widget _pieRep({
  required int pagina,
  required int paginas,
  required String detalle,
  required bool cargando,
  required VoidCallback onPrev,
  required VoidCallback onNext,
}) => Row(
  children: [
    Text('Página $pagina de ${paginas < 1 ? 1 : paginas}'),
    const SizedBox(width: 8),
    Text(detalle, style: const TextStyle(color: Tk.textoSuave)),
    const Spacer(),
    OutlinedButton(
      onPressed: pagina <= 1 || cargando ? null : onPrev,
      child: const Text('Anterior'),
    ),
    const SizedBox(width: 6),
    OutlinedButton(
      onPressed: pagina >= paginas || cargando ? null : onNext,
      child: const Text('Siguiente'),
    ),
  ],
);

Future<String> _elegirFecha(BuildContext c, String actual) async {
  final f = await showDatePicker(
    context: c,
    initialDate: DateTime.tryParse(actual) ?? DateTime.now(),
    firstDate: DateTime(2000),
    lastDate: DateTime(2200),
  );
  return f == null ? actual : ymd(f);
}

String _tipoMovimiento(String t) => switch (t) {
  'Venta' => 'Venta a crédito',
  'Cobro' => 'Abono a crédito',
  'Anulacion' => 'Anulación de abono',
  'Devolucion' => 'Devolución de venta a crédito',
  _ => t,
};

// ======================================================= Estado de cuenta
const _colsMov = [
  ColRep('fechaUtc', 'Fecha', tipo: TipoCol.fechaHora),
  ColRep('tipoTexto', 'Tipo'),
  ColRep('documentoId', 'Referencia', tipo: TipoCol.entero),
  ColRep('cargo', 'Cargo', tipo: TipoCol.dinero),
  ColRep('abono', 'Abono', tipo: TipoCol.dinero),
  ColRep('reintegro', 'Reintegro', tipo: TipoCol.dinero),
  ColRep('saldo', 'Saldo', tipo: TipoCol.dinero),
];

/// Modal "Estado de cuenta de crédito" de un cliente (`EstadoCuentaCreditoComponent`).
/// El saldo por fila y los totales son los del backend: nunca se recalculan.
class EstadoCuentaDialog extends ConsumerStatefulWidget {
  const EstadoCuentaDialog({super.key, required this.clienteId});
  final int clienteId;

  @override
  ConsumerState<EstadoCuentaDialog> createState() => _EstadoCuentaState();
}

class _EstadoCuentaState extends ConsumerState<EstadoCuentaDialog> {
  String _desde = '', _hasta = '', _error = '';
  int _pagina = 1;
  bool _cargando = false, _exportando = false;
  EstadoCuenta? _e;
  int _solicitud = 0;

  @override
  void initState() {
    super.initState();
    _consultar();
  }

  Future<void> _consultar() async {
    final id = ++_solicitud;
    setState(() {
      _cargando = true;
      _error = '';
    });
    try {
      final e = await ref
          .read(reportesRepositoryProvider)
          .estadoCuenta(
            widget.clienteId,
            desde: _desde,
            hasta: _hasta,
            pagina: _pagina,
          );
      if (mounted && id == _solicitud) setState(() => _e = e);
    } on ApiException catch (e) {
      if (!mounted || id != _solicitud) return;
      setState(() {
        _e = null;
        _error = e.statusCode == 403
            ? 'No tienes permiso para consultar reportes de crédito.'
            : (e.statusCode == 404 && e.message.isEmpty
                  ? 'El cliente indicado no existe.'
                  : e.message);
      });
    } finally {
      if (mounted && id == _solicitud) setState(() => _cargando = false);
    }
  }

  bool _fechasValidas() {
    if (_desde.isNotEmpty &&
        _hasta.isNotEmpty &&
        _desde.compareTo(_hasta) > 0) {
      setState(
        () => _error = 'La fecha desde no puede ser mayor que la fecha hasta.',
      );
      return false;
    }
    return true;
  }

  List<Map<String, dynamic>> _conTipo(List<Map<String, dynamic>> l) => [
    for (final m in l)
      {...m, 'tipoTexto': _tipoMovimiento('${m['tipo'] ?? ''}')},
  ];

  /// Todas las páginas del período (máx. 5 000 movimientos), como la web.
  Future<DocReporte?> _documento() async {
    final e = _e;
    if (e == null) return null;
    final repo = ref.read(reportesRepositoryProvider);
    final primera = await repo.estadoCuenta(
      widget.clienteId,
      desde: _desde,
      hasta: _hasta,
      tamano: 100,
    );
    if (primera.totalPaginas > 50) {
      throw ApiException(
        'El estado de cuenta es demasiado extenso para exportar; acota el período.',
      );
    }
    final movs = [...primera.movimientos];
    for (var p = 2; p <= primera.totalPaginas; p++) {
      movs.addAll(
        (await repo.estadoCuenta(
          widget.clienteId,
          desde: _desde,
          hasta: _hasta,
          pagina: p,
          tamano: 100,
        )).movimientos,
      );
    }
    final r = primera.resumen;
    final cli = primera.cliente;
    final periodo =
        '${(primera.desde ?? '').isEmpty ? 'Historial completo' : primera.desde} - ${(primera.hasta ?? '').isEmpty ? 'hoy' : primera.hasta}';
    return DocReporte(
      titulo: 'Estado de cuenta de crédito - ${cli['nombre'] ?? ''}',
      nombreArchivo: 'Estado_Cuenta',
      filtros:
          'Cuenta: ${cli['numeroCuenta'] ?? '-'} | Período: $periodo | '
          'Saldo inicial: ${dineroL(numeroDe(r['saldoInicial']))} | '
          'Cargos: ${dineroL(numeroDe(r['cargos']))} | '
          'Abonos: ${dineroL(numeroDe(r['abonos']))} | '
          'Saldo final: ${dineroL(numeroDe(r['saldoFinal']))} | '
          'Reintegros (informativo): ${dineroL(numeroDe(r['reintegros']))}',
      columnas: _colsMov,
      filas: _conTipo(movs),
    );
  }

  Future<void> _exportar(Future<Object?> Function(DocReporte d) accion) async {
    if (_exportando || _cargando || _e == null) return;
    final aviso = ref.read(avisoProvider.notifier);
    setState(() {
      _exportando = true;
      _error = '';
    });
    try {
      final d = await _documento();
      if (d != null) await accion(d);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      aviso.error('No fue posible generar el documento: $e');
    } finally {
      if (mounted) setState(() => _exportando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = _e;
    final cli = e?.cliente ?? const {};
    final r = e?.resumen ?? const {};
    final hab = cli['creditoHabilitado'] == true;
    Widget fecha(String et, String v, ValueChanged<String> on) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        EtiquetaCampo(et),
        OutlinedButton(
          onPressed: _cargando
              ? null
              : () async => on(await _elegirFecha(context, v)),
          child: Text(v.isEmpty ? 'aaaa-mm-dd' : v),
        ),
      ],
    );
    return AppDialog(
      titulo: 'Estado de cuenta de crédito',
      ancho: 1100,
      onCerrar: () => Navigator.of(context).pop(),
      footer: Row(
        children: [
          OutlinedButton.icon(
            onPressed: _cargando || _exportando || e == null
                ? null
                : () => _exportar((d) async {
                    await imprimirReporte(d);
                    return null;
                  }),
            icon: const FaIcon(FontAwesomeIcons.print, size: 13),
            label: Text(_exportando ? 'Preparando...' : 'Imprimir'),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: _cargando || _exportando || e == null
                ? null
                : () => _exportar(abrirEnExcel),
            icon: const FaIcon(FontAwesomeIcons.fileExcel, size: 13),
            label: const Text('Excel'),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: _cargando || _exportando || e == null
                ? null
                : () => _exportar(abrirEnPdf),
            icon: const FaIcon(FontAwesomeIcons.filePdf, size: 13),
            label: const Text('PDF'),
          ),
          const Spacer(),
          BtnSecundario('Cerrar', onPressed: () => Navigator.of(context).pop()),
        ],
      ),
      child: SizedBox(
        height: 560,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (e != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(10),
                color: const Color(0xFFF1F3F6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${cli['nombre'] ?? ''}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        if ('${cli['numeroCuenta'] ?? ''}'.isNotEmpty)
                          Text('Cuenta ${cli['numeroCuenta']}'),
                        if (!hab) const Text('Crédito deshabilitado'),
                        Text(
                          'Período: ${(e.desde ?? '').isEmpty ? 'Historial completo' : e.desde} — ${(e.hasta ?? '').isEmpty ? 'hoy' : e.hasta} · Consultado ${fechaHoraHn(e.fechaConsultaUtc)}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Tk.textoSuave,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      'Balance actual registrado: ${dineroL(numeroDe(cli['balanceActual']))}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Tk.textoSuave,
                      ),
                    ),
                  ],
                ),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                fecha('Desde', _desde, (v) => setState(() => _desde = v)),
                const SizedBox(width: 10),
                fecha('Hasta', _hasta, (v) => setState(() => _hasta = v)),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: _cargando
                      ? null
                      : () {
                          if (!_fechasValidas()) return;
                          _pagina = 1;
                          _consultar();
                        },
                  child: const Text('Consultar'),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: _cargando
                      ? null
                      : () {
                          _desde = '';
                          _hasta = '';
                          _pagina = 1;
                          _consultar();
                        },
                  child: const Text('Historial completo'),
                ),
                const Spacer(),
                OutlinedButton(
                  onPressed: _cargando ? null : _consultar,
                  child: const Text('Actualizar'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_error.isNotEmpty) AlertaCat(_error, accion: _consultar),
            if (_cargando)
              const Text(
                'Cargando estado de cuenta...',
                style: TextStyle(color: Tk.textoSuave),
              ),
            if (!_cargando && e != null) ...[
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  _tarjeta(
                    'Saldo inicial',
                    dineroL(numeroDe(r['saldoInicial'])),
                  ),
                  _tarjeta('Cargos', dineroL(numeroDe(r['cargos']))),
                  _tarjeta(
                    'Abonos y reducciones',
                    dineroL(numeroDe(r['abonos'])),
                  ),
                  _tarjeta('Saldo final', dineroL(numeroDe(r['saldoFinal']))),
                  _tarjeta(
                    'Reintegros (informativo)',
                    dineroL(numeroDe(r['reintegros'])),
                    ancho: 190,
                  ),
                ],
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  'El saldo corresponde al cierre del período. «Abonos y reducciones» incluye la reducción de deuda por devoluciones; los reintegros entregados al cliente no reducen la deuda.',
                  style: TextStyle(fontSize: 12, color: Tk.textoSuave),
                ),
              ),
              Expanded(
                child: Builder(
                  builder: (_) {
                    final movs = _conTipo(e.movimientos);
                    return _TablaRep(
                      columnas: _colsMov,
                      vacio: 'Sin movimientos en el período',
                      filas: [
                        for (final m in movs)
                          [
                            for (final c in _colsMov)
                              formatearCelda(c, m[c.key]),
                          ],
                      ],
                      anchoAcciones: 110,
                      acciones: (i) {
                        final d = entero(movs[i]['diarioId']);
                        return d > 0
                            ? Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: () =>
                                      TicketDialog.mostrarDiario(context, d),
                                  child: const Text('Comprobante'),
                                ),
                              )
                            : const Align(
                                alignment: Alignment.centerRight,
                                child: Text(
                                  'No disponible',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Tk.textoSuave,
                                  ),
                                ),
                              );
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 6),
              _pieRep(
                pagina: _pagina,
                paginas: e.totalPaginas,
                detalle: '(${e.totalItems} movimientos)',
                cargando: _cargando,
                onPrev: () {
                  _pagina--;
                  _consultar();
                },
                onNext: () {
                  _pagina++;
                  _consultar();
                },
              ),
            ] else
              const Spacer(),
          ],
        ),
      ),
    );
  }
}

// ======================================================= Cartera de crédito
const _colsClientes = [
  ColRep('nombre', 'Cliente'),
  ColRep('numeroCuenta', 'Cuenta'),
  ColRep('facturas', 'Facturas', tipo: TipoCol.entero),
  ColRep('saldoPendiente', 'Pendiente', tipo: TipoCol.dinero),
  ColRep('saldoVencido', 'Vencido', tipo: TipoCol.dinero),
  ColRep('alDia', 'Al día', tipo: TipoCol.dinero),
  ColRep('vencido1A30', '1–30', tipo: TipoCol.dinero),
  ColRep('vencido31A60', '31–60', tipo: TipoCol.dinero),
  ColRep('vencido61A90', '61–90', tipo: TipoCol.dinero),
  ColRep('vencidoMas90', '>90', tipo: TipoCol.dinero),
  ColRep('maximoDiasAtraso', 'Máx. atraso', tipo: TipoCol.entero),
];

const _colsFacturas = [
  ColRep('nombre', 'Cliente'),
  ColRep('numeroCuenta', 'Cuenta'),
  ColRep('transaccionId', 'Transacción', tipo: TipoCol.entero),
  ColRep('fechaEmisionUtc', 'Emisión', tipo: TipoCol.fechaHora),
  ColRep('fechaVencimiento', 'Vencimiento', tipo: TipoCol.fechaSola),
  ColRep('importeOriginal', 'Importe original', tipo: TipoCol.dinero),
  ColRep('importeDevuelto', 'Devuelto', tipo: TipoCol.dinero),
  ColRep('saldoPendiente', 'Saldo pendiente', tipo: TipoCol.dinero),
  ColRep('diasAtraso', 'Días atraso', tipo: TipoCol.entero),
];

/// Cartera de crédito actual: por cliente y por factura (`ReporteCarteraCreditoComponent`).
/// El resumen abarca todos los resultados filtrados, nunca solo la página visible.
class ReporteCarteraCreditoPage extends ConsumerStatefulWidget {
  const ReporteCarteraCreditoPage({super.key});

  @override
  ConsumerState<ReporteCarteraCreditoPage> createState() => _CarteraState();
}

class _CarteraState extends ConsumerState<ReporteCarteraCreditoPage> {
  final _filtro = TextEditingController();
  bool _soloVencidos = false, _porCliente = true, _cargando = false;
  int? _clienteId;
  String _clienteNombre = '', _error = '';
  int _pagina = 1, _solicitud = 0;
  Cartera? _c;

  @override
  void dispose() {
    _filtro.dispose();
    super.dispose();
  }

  Future<void> _fetch() async {
    if (_cargando) return;
    final id = ++_solicitud;
    setState(() {
      _cargando = true;
      _error = '';
    });
    try {
      final c = await ref
          .read(reportesRepositoryProvider)
          .cartera(
            porCliente: _porCliente,
            clienteId: _clienteId,
            filtro: _filtro.text,
            soloVencidos: _soloVencidos,
            pagina: _pagina,
          );
      if (!mounted || id != _solicitud) return;
      setState(() {
        _c = c;
        _pagina = c.paginaActual < 1 ? 1 : c.paginaActual;
      });
    } on ApiException catch (e) {
      if (!mounted || id != _solicitud) return;
      setState(() {
        _c = null;
        _error = e.statusCode == 403
            ? 'No tienes permiso para consultar reportes de crédito.'
            : e.message;
      });
    } finally {
      if (mounted && id == _solicitud) setState(() => _cargando = false);
    }
  }

  void _generar() {
    _pagina = 1;
    _fetch();
  }

  void _limpiar() {
    _solicitud++;
    setState(() {
      _filtro.clear();
      _soloVencidos = false;
      _clienteId = null;
      _clienteNombre = '';
      _porCliente = true;
      _pagina = 1;
      _c = null;
      _error = '';
      _cargando = false;
    });
  }

  void _vista(bool porCliente) {
    if (_porCliente == porCliente || _cargando) return;
    setState(() => _porCliente = porCliente);
    _pagina = 1;
    _fetch();
  }

  List<ColRep> get _cols => _porCliente ? _colsClientes : _colsFacturas;

  List<Map<String, dynamic>> _filasVista(Cartera c) => [
    for (final f in c.filas)
      {
        ...f,
        'nombre':
            '${f['nombre'] ?? ''}${f['creditoHabilitado'] == false ? ' (crédito deshabilitado)' : ''}',
      },
  ];

  Future<void> _imprimir() async {
    final c = _c;
    if (c == null || c.filas.isEmpty) return;
    final filtros = [
      if (_clienteId != null) 'Cliente: $_clienteNombre',
      if (_filtro.text.trim().isNotEmpty) 'Filtro: ${_filtro.text.trim()}',
      if (_soloVencidos) 'Solo facturas vencidas',
    ];
    await imprimirReporte(
      DocReporte(
        titulo:
            'Cartera de crédito - ${_porCliente ? 'Por cliente' : 'Por factura'}',
        filtros:
            'Corte ${c.fechaCorte ?? ''} | Página $_pagina de ${c.totalPaginas} de ${c.totalItems} registros (vista parcial)${filtros.isEmpty ? '' : ' | ${filtros.join(' | ')}'}',
        columnas: _cols,
        filas: _filasVista(c),
        nombreArchivo: 'Cartera_Credito',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    return VeloCarga(
      cargando: _cargando,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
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
                        'Cartera de crédito',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 17,
                        ),
                      ),
                      Text(
                        'Cartera actual${c?.fechaCorte != null ? ' · corte ${c!.fechaCorte}' : ''}${c?.fechaConsultaUtc != null ? ' · consultado ${fechaHoraHn(c!.fechaConsultaUtc)}' : ''}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Tk.textoSuave,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: _cargando || c == null ? null : _fetch,
                  icon: const FaIcon(FontAwesomeIcons.rotateRight, size: 13),
                  label: const Text('Actualizar'),
                ),
                TextButton.icon(
                  onPressed: _cargando || c == null || c.filas.isEmpty
                      ? null
                      : _imprimir,
                  icon: const FaIcon(FontAwesomeIcons.print, size: 13),
                  label: const Text('Imprimir página'),
                ),
              ],
            ),
            const Divider(height: 14, color: Tk.bordeSuave),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 270, child: _panel()),
                  const SizedBox(width: 12),
                  Expanded(child: _cuerpo(c)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _panel() => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      border: Border.all(color: Tk.bordeSuave),
      borderRadius: BorderRadius.circular(6),
      color: Colors.white,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('Filtros', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        CampoTexto(
          etiqueta: 'Cliente o número de cuenta',
          controller: _filtro,
          maxLength: 100,
          hint: 'Nombre completo o cuenta',
          onEnviar: (_) => _generar(),
        ),
        const SizedBox(height: 8),
        InkWell(
          onTap: _cargando
              ? null
              : () => setState(() => _soloVencidos = !_soloVencidos),
          child: Row(
            children: [
              Checkbox(
                value: _soloVencidos,
                onChanged: _cargando
                    ? null
                    : (v) => setState(() => _soloVencidos = v ?? false),
              ),
              const Flexible(child: Text('Solo facturas vencidas')),
            ],
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _cargando ? null : _generar,
            child: const Text('Generar'),
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: _cargando ? null : _limpiar,
            child: const Text('Limpiar'),
          ),
        ),
      ],
    ),
  );

  Widget _cuerpo(Cartera? c) {
    if (_error.isNotEmpty) {
      return Align(
        alignment: Alignment.topLeft,
        child: AlertaCat(_error, accion: _fetch),
      );
    }
    if (c == null) {
      return Center(
        child: Text(
          _cargando ? 'Cargando cartera...' : 'Indica los filtros y pulsa Generar para consultar la cartera actual.',
          style: const TextStyle(color: Tk.textoSuave),
        ),
      );
    }
    final r = c.resumen;
    String d(String k) => dineroL(numeroDe(r[k]));
    final filas = _filasVista(c);
    final cols = _cols;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _pestana('Por cliente', _porCliente, () => _vista(true)),
            _pestana('Por factura', !_porCliente, () => _vista(false)),
          ],
        ),
        const SizedBox(height: 8),
        if (_clienteId != null)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            color: const Color(0xFFF1F3F6),
            child: Row(
              children: [
                Text('Cliente: $_clienteNombre'),
                const Spacer(),
                IconButton(
                  tooltip: 'Quitar filtro de cliente',
                  visualDensity: VisualDensity.compact,
                  icon: const FaIcon(FontAwesomeIcons.xmark, size: 13),
                  onPressed: () {
                    setState(() {
                      _clienteId = null;
                      _clienteNombre = '';
                    });
                    _generar();
                  },
                ),
              ],
            ),
          ),
        if (_soloVencidos)
          const Padding(
            padding: EdgeInsets.only(bottom: 6),
            child: Text(
              'Las cifras del resumen y del detalle incluyen solo las facturas vencidas del conjunto filtrado.',
              style: TextStyle(fontSize: 12, color: Tk.textoSuave),
            ),
          ),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            _tarjeta('Clientes', '${entero(r['clientes'])}'),
            _tarjeta('Facturas', '${entero(r['facturas'])}'),
            _tarjeta('Saldo pendiente', d('saldoPendiente')),
            _tarjeta('Vencido', d('saldoVencido'), color: Tk.peligro),
            _tarjeta('Al día', d('alDia')),
            _tarjeta('Vencido 1–30', d('vencido1A30')),
            _tarjeta('Vencido 31–60', d('vencido31A60')),
            _tarjeta('Vencido 61–90', d('vencido61A90')),
            _tarjeta('Vencido >90', d('vencidoMas90')),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: _TablaRep(
            columnas: cols,
            vacio: _porCliente
                ? 'No hay clientes con saldo pendiente para los filtros indicados'
                : 'No hay facturas pendientes para los filtros indicados',
            filas: [
              for (final f in filas)
                [for (final x in cols) formatearCelda(x, f[x.key])],
            ],
            anchoAcciones: _porCliente ? 250 : 130,
            acciones: (i) {
              final f = c.filas[i];
              final id = entero(f['clienteId']);
              return FittedBox(
                alignment: Alignment.centerRight,
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (_porCliente)
                      TextButton(
                        onPressed: _cargando
                            ? null
                            : () {
                                setState(() {
                                  _clienteId = id;
                                  _clienteNombre = '${f['nombre'] ?? ''}'
                                      .trim();
                                  _porCliente = false;
                                });
                                _generar();
                              },
                        child: const Text('Facturas'),
                      ),
                    TextButton(
                      onPressed: () => showDialog<void>(
                        context: context,
                        barrierDismissible: false,
                        builder: (_) => EstadoCuentaDialog(clienteId: id),
                      ),
                      child: Text(_porCliente ? 'Estado de cuenta' : 'Estado'),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        _pieRep(
          pagina: _pagina,
          paginas: c.totalPaginas,
          detalle: '(${c.totalItems} ${_porCliente ? 'clientes' : 'facturas'})',
          cargando: _cargando,
          onPrev: () {
            _pagina--;
            _fetch();
          },
          onNext: () {
            _pagina++;
            _fetch();
          },
        ),
      ],
    );
  }

  Widget _pestana(String t, bool activa, VoidCallback f) => InkWell(
    onTap: f,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: activa ? Tk.primario : Colors.transparent,
            width: 2,
          ),
        ),
      ),
      child: Text(
        t,
        style: TextStyle(
          fontWeight: FontWeight.w500,
          color: activa ? Tk.primario : Tk.textoMedio,
        ),
      ),
    ),
  );
}
