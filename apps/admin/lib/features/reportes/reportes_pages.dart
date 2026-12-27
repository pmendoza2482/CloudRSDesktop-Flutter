import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/articulos_repository.dart';
import '../../data/catalogos_repository.dart';
import '../../data/personas_repository.dart';
import '../../data/reportes_repository.dart';
import 'reporte_modelo.dart';
import 'reporte_page.dart';

/// Filtros `{joinWithPrevious, field, operator, value}` del contrato de `/Reportes/*`.
List<Map<String, dynamic>> _filtros(
  ConsultaRep q, {
  String Function(ParamActivo p)? campo,
  String Function(ParamActivo p)? valor,
  bool conJoin = true,
}) {
  final v = q.validos;
  return [
    for (var i = 0; i < v.length; i++)
      {
        'joinWithPrevious': i == 0 ? '' : (conJoin ? v[i].join : 'AND'),
        'field': campo?.call(v[i]) ?? v[i].def.key,
        'operator': v[i].def.tipo == TipoParam.fecha ? v[i].op : '=',
        'value': valor?.call(v[i]) ?? v[i].valor.trim(),
      },
  ];
}

const _estadoCompras = [
  OpcionRep('abiertas', 'Abiertas'),
  OpcionRep('cerradas', 'Cerradas'),
];

// ---------------------------------------------------------------- Compras
final _compras = ConfigReporte(
  titulo: 'Reporte de Compras',
  subtitulo: 'Listado paginado',
  nombreArchivo: 'Reporte_Compras',
  columnas: const [
    ColRep('numero', 'No.', sortKey: 'numero'),
    ColRep('titulo', 'Título', sortKey: 'titulo'),
    ColRep(
      'fechaCreacion',
      'Fecha Creación',
      tipo: TipoCol.fechaHora,
      sortKey: 'fechaCreacion',
    ),
    ColRep('proveedor', 'Proveedor', sortKey: 'proveedor'),
    ColRep('estado', 'Estado', sortKey: 'estado'),
    ColRep(
      'cantidadOrdenada',
      'Ordenada',
      tipo: TipoCol.numero,
      sortKey: 'cantidadOrdenada',
    ),
    ColRep(
      'cantidadRecibida',
      'Recibida',
      tipo: TipoCol.numero,
      sortKey: 'cantidadRecibida',
    ),
    ColRep('subTotal', 'SubTotal', tipo: TipoCol.dinero, sortKey: 'subTotal'),
    ColRep('impuesto', 'IMP', tipo: TipoCol.dinero, sortKey: 'impuesto'),
    ColRep('total', 'Total', tipo: TipoCol.dinero, sortKey: 'total'),
  ],
  defs: const [
    DefParam('TransaccionNumero', 'Transacción Número', TipoParam.texto),
    DefParam('Estado', 'Estado', TipoParam.combo, opciones: _estadoCompras),
    DefParam('Proveedor', 'Proveedor', TipoParam.combo),
    DefParam('FechaTransaccion', 'Fecha Transacción', TipoParam.fecha),
    DefParam('FechaCreacion', 'Fecha Creación', TipoParam.fecha),
  ],
  cargarOpciones: (ref) async => {
    'Proveedor': [
      for (final o
          in await ref.read(articulosRepositoryProvider).proveedoresCombo())
        OpcionRep('${o.id}', o.texto),
    ],
  },
  consultar: (ref, q) => ref.read(reportesRepositoryProvider).compras({
    'pageNumber': q.pagina,
    'pageSize': q.tamano,
    if (q.sortField != null) ...{
      'sortField': q.sortField,
      'sortDirection': q.desc ? 'desc' : 'asc',
    },
    if (q.validos.isNotEmpty)
      'filters': _filtros(
        q,
        campo: (p) => p.def.key == 'Proveedor' ? 'ProveedorId' : p.def.key,
      ),
  }),
  // El endpoint devuelve el conjunto filtrado completo: los totales suman todas las filas.
  totales: (t) => {
    'cantidadOrdenada': sumaCol(t.filas, 'cantidadOrdenada'),
    'cantidadRecibida': sumaCol(t.filas, 'cantidadRecibida'),
    'subTotal': sumaCol(t.filas, 'subTotal'),
    'impuesto': sumaCol(t.filas, 'impuesto'),
    'total': sumaCol(t.filas, 'total'),
  },
  tarjetas: const [
    TarjetaRep('Total', 'total', TipoCol.dinero),
    TarjetaRep('Ordenada', 'cantidadOrdenada', TipoCol.numero),
    TarjetaRep('Recibida', 'cantidadRecibida', TipoCol.numero),
    TarjetaRep('SubTotal', 'subTotal', TipoCol.dinero),
    TarjetaRep('IMP', 'impuesto', TipoCol.dinero),
  ],
  clavesTotal: const {'total'},
  exportaTodo: false,
);

class ReporteComprasPage extends StatelessWidget {
  const ReporteComprasPage({super.key});
  @override
  Widget build(BuildContext context) => ReportePagina(config: _compras);
}

// ---------------------------------------------------------------- Ventas detalladas
Future<Map<String, List<OpcionRep>>> _opcionesVentas(WidgetRef ref) async {
  final art = ref.read(articulosRepositoryProvider);
  final out = <String, List<OpcionRep>>{};
  final deps = await art.departamentosCombo();
  out['Departamento'] = [for (final d in deps) OpcionRep(d.texto, d.texto)];
  // Cliente (se publica al llegar para no bloquear el resto).
  try {
    final cl = await ref
        .read(personasRepositoryProvider)
        .clientes(pagina: 1, tamano: 1000);
    out['Cliente'] = [
      for (final c in cl.items)
        () {
          final n = '${c.nombres} ${c.apellidos}'.trim();
          return OpcionRep(n, n.isEmpty ? 'Cliente #${c.id}' : n);
        }(),
    ];
  } catch (_) {
    out['Cliente'] = const [];
  }
  try {
    final nombres = <String>{};
    for (final d in deps) {
      for (final c in await art.categoriasPorDepartamento(d.id)) {
        nombres.add(c.texto);
      }
    }
    out['Categoria'] = [for (final n in nombres) OpcionRep(n, n)];
  } catch (_) {
    out['Categoria'] = const [];
  }
  return out;
}

final _ventas = ConfigReporte(
  titulo: 'Reporte de Ventas',
  subtitulo: 'Listado paginado',
  nombreArchivo: 'Reporte_Ventas',
  columnas: const [
    ColRep(
      'fechaTransaccion',
      'Fecha Transacción',
      tipo: TipoCol.fechaHora,
      sortKey: 'fechaTransaccion',
    ),
    ColRep('departamento', 'Departamento', sortKey: 'departamento'),
    ColRep('categoria', 'Categoría', sortKey: 'categoria'),
    ColRep('codigo', 'Código', sortKey: 'codigo'),
    ColRep('descripcion', 'Descripción', sortKey: 'descripcion'),
    ColRep('cantidad', 'Cantidad', tipo: TipoCol.numero, sortKey: 'cantidad'),
    ColRep('precio', 'Precio', tipo: TipoCol.dinero, sortKey: 'precio'),
    ColRep(
      'impuestoSobreVentas',
      'Impuesto',
      tipo: TipoCol.dinero,
      sortKey: 'impuestoSobreVentas',
    ),
    ColRep(
      'totalVenta',
      'Total Venta',
      tipo: TipoCol.dinero,
      sortKey: 'totalVenta',
    ),
    ColRep(
      'transaccionId',
      'Transacción Id',
      tipo: TipoCol.entero,
      sortKey: 'transaccionId',
    ),
    ColRep('costo', 'Costo', tipo: TipoCol.dinero, sortKey: 'costo'),
    ColRep('profit', 'Profit', tipo: TipoCol.dinero, sortKey: 'profit'),
    ColRep(
      'profitMargin',
      'Profit %',
      tipo: TipoCol.fraccion,
      sortKey: 'profitMargin',
    ),
    ColRep('numeroCaja', 'Caja', tipo: TipoCol.entero, sortKey: 'numeroCaja'),
    ColRep('cliente', 'Cliente', sortKey: 'cliente'),
    ColRep('numeroCuenta', 'Número Cuenta', sortKey: 'numeroCuenta'),
    ColRep('usuario', 'Usuario', sortKey: 'usuario'),
    ColRep('proveedor', 'Proveedor', sortKey: 'proveedor'),
  ],
  defs: const [
    DefParam('Departamento', 'Departamento', TipoParam.combo),
    DefParam('Categoria', 'Categoría', TipoParam.combo),
    DefParam('Cliente', 'Cliente', TipoParam.combo),
    DefParam('FechaTransaccion', 'Fecha Transacción', TipoParam.fecha),
    DefParam('Codigo', 'Código', TipoParam.texto),
    DefParam('Descripcion', 'Descripción', TipoParam.texto),
    DefParam('TransaccionId', 'Transacción Id', TipoParam.texto),
    DefParam('NumeroCuenta', 'Número Cuenta', TipoParam.texto),
  ],
  cargarOpciones: _opcionesVentas,
  consultar: (ref, q) {
    final f = _filtros(q);
    return ref.read(reportesRepositoryProvider).ventas({
      'pageNumber': q.pagina,
      'pageSize': q.tamano,
      'sortField': q.sortField ?? 'Codigo',
      'sortDirection': q.sortField != null ? (q.desc ? 'desc' : 'asc') : 'desc',
      'filters': f.isNotEmpty
          ? f
          : [
              {
                'joinWithPrevious': '',
                'field': '',
                'operator': '',
                'value': '',
              },
            ],
    });
  },
  totales: (t) {
    final x = t.totales;
    if (x != null) return x;
    return {'totalVenta': sumaCol(t.filas, 'totalVenta')};
  },
  tarjetas: const [
    TarjetaRep('Ventas', 'totalVenta', TipoCol.dinero),
    TarjetaRep('Unidades', 'cantidad', TipoCol.numero),
    TarjetaRep('Impuestos', 'impuestoSobreVentas', TipoCol.dinero),
    TarjetaRep('Costo total', 'costo', TipoCol.dinero),
    TarjetaRep('Utilidad', 'profit', TipoCol.dinero),
  ],
  clavesTotal: const {'totalVenta'},
);

class ReporteVentasPage extends StatelessWidget {
  const ReporteVentasPage({super.key});
  @override
  Widget build(BuildContext context) => ReportePagina(config: _ventas);
}

// ---------------------------------------------------------------- Ventas resumidas
String? _validarFechasResumen(List<ParamActivo> ps) {
  final (desde, hasta) = _desdeHasta(ps);
  // Las fechas son opcionales; solo se validan cuando se capturaron ambas.
  if (desde.isEmpty || hasta.isEmpty) return null;
  if (desde.compareTo(hasta) > 0) {
    return 'La fecha desde no puede ser mayor que la fecha hasta.';
  }
  final d1 = DateTime.tryParse(desde), d2 = DateTime.tryParse(hasta);
  if (d1 != null && d2 != null && d2.difference(d1).inDays + 1 > 366) {
    return 'El rango de fechas no puede superar 366 días.';
  }
  return null;
}

// '>=' (o '=') → desde; '<=' (o '=') → hasta.
(String, String) _desdeHasta(List<ParamActivo> ps) {
  final f = ps.where((p) => p.def.tipo == TipoParam.fecha).toList();
  final d = f.where((p) => p.op == '>=' || p.op == '=').firstOrNull;
  final h = f.where((p) => p.op == '<=' || p.op == '=').firstOrNull;
  return (d?.valor.trim() ?? '', h?.valor.trim() ?? '');
}

final _resumidas = ConfigReporte(
  titulo: 'Ventas resumidas',
  subtitulo: 'Resumen por departamento',
  nombreArchivo: 'Ventas_Resumidas',
  columnas: const [
    ColRep('departamento', 'Departamento', sortKey: 'departamento'),
    ColRep('cantidad', 'Unidades', tipo: TipoCol.numero, sortKey: 'cantidad'),
    ColRep('ventaTotal', 'Ventas', tipo: TipoCol.dinero, sortKey: 'ventaTotal'),
    ColRep(
      'impuestoSobreVentas',
      'Impuestos',
      tipo: TipoCol.dinero,
      sortKey: 'impuestoSobreVentas',
    ),
    ColRep(
      'costoTotal',
      'Costo total',
      tipo: TipoCol.dinero,
      sortKey: 'costoTotal',
    ),
    ColRep(
      'utilidadTotal',
      'Utilidad',
      tipo: TipoCol.dinero,
      sortKey: 'utilidadTotal',
    ),
    ColRep(
      'margenPorcentaje',
      'Margen %',
      tipo: TipoCol.porcentaje,
      sortKey: 'margenPorcentaje',
    ),
  ],
  defs: const [
    DefParam('FechaTransaccion', 'Fecha transacción', TipoParam.fecha),
    DefParam('Departamento', 'Departamento', TipoParam.combo),
    DefParam('Caja', 'Caja', TipoParam.combo),
    DefParam(
      'TipoMovimiento',
      'Tipo de movimiento',
      TipoParam.combo,
      valorInicial: 'Todos',
      opciones: [
        OpcionRep('Todos', 'Ventas y devoluciones'),
        OpcionRep('Ventas', 'Ventas'),
        OpcionRep('Devoluciones', 'Devoluciones'),
      ],
    ),
  ],
  permiteOr: false,
  validar: _validarFechasResumen,
  cargarOpciones: (ref) async {
    final deps = await ref
        .read(articulosRepositoryProvider)
        .departamentosCombo();
    final cat = ref.read(catalogosRepositoryProvider);
    final cajas = <OpcionRep>[];
    var p = 1, paginas = 1;
    do {
      final r = await cat.terminales(pagina: p, tamano: 100);
      cajas.addAll([
        for (final t in r.items)
          OpcionRep('${t.id}', '${t.numero} ${t.descripcion}'.trim()),
      ]);
      paginas = r.totalPaginas;
      p++;
    } while (p <= paginas);
    return {
      'Departamento': [
        const OpcionRep('sin', 'Sin departamento'),
        for (final d in deps) OpcionRep('${d.id}', d.texto),
      ],
      'Caja': cajas,
    };
  },
  sortInicial: 'ventaTotal',
  descInicial: true,
  tamano: 25,
  tamanos: const [25, 50, 100, 200],
  tamanoExportar: 200,
  consultar: (ref, q) {
    ParamActivo? de(String k) =>
        q.validos.where((p) => p.def.key == k).firstOrNull;
    final dep = de('Departamento')?.valor ?? '';
    final caja = de('Caja')?.valor ?? '';
    final tipo = q.params
        .where((p) => p.def.key == 'TipoMovimiento')
        .firstOrNull;
    final (desde, hasta) = _desdeHasta(q.validos);
    return ref.read(reportesRepositoryProvider).ventasResumidas({
      'fechaDesde': desde.isEmpty ? null : desde,
      'fechaHasta': hasta.isEmpty ? null : hasta,
      'departamentoId': dep.isNotEmpty && dep != 'sin'
          ? int.tryParse(dep)
          : null,
      'soloSinDepartamento': dep == 'sin',
      'terminalId': caja.isNotEmpty ? int.tryParse(caja) : null,
      'tipoMovimiento': (tipo?.valor.isNotEmpty ?? false)
          ? tipo!.valor
          : 'Todos',
      'pageNumber': q.pagina,
      'pageSize': q.tamano,
      'sortField': q.sortField,
      'sortDirection': q.desc ? 'desc' : 'asc',
    });
  },
  tarjetas: const [
    TarjetaRep('Ventas', 'ventaTotal', TipoCol.dinero),
    TarjetaRep('Unidades', 'cantidad', TipoCol.numero),
    TarjetaRep('Impuestos', 'impuestoSobreVentas', TipoCol.dinero),
    TarjetaRep('Costo total', 'costoTotal', TipoCol.dinero),
    TarjetaRep('Utilidad', 'utilidadTotal', TipoCol.dinero),
    TarjetaRep('Margen', 'margenPorcentaje', TipoCol.porcentaje),
  ],
  clavesTotal: const {
    'cantidad',
    'ventaTotal',
    'impuestoSobreVentas',
    'costoTotal',
    'utilidadTotal',
    'margenPorcentaje',
  },
);

class ReporteVentasResumidasPage extends StatelessWidget {
  const ReporteVentasResumidasPage({super.key});
  @override
  Widget build(BuildContext context) => ReportePagina(config: _resumidas);
}

// ---------------------------------------------------------------- Mejores clientes
final _mejores = ConfigReporte(
  titulo: 'Reporte de Mejores Clientes',
  subtitulo: 'Listado paginado',
  nombreArchivo: 'Reporte_Mejores_Clientes',
  columnas: const [
    ColRep('numeroCuenta', 'Número Cuenta', sortKey: 'NumeroCuenta'),
    ColRep('cliente', 'Cliente', sortKey: 'Cliente'),
    ColRep('cantidad', 'Cantidad', tipo: TipoCol.numero, sortKey: 'Cantidad'),
    ColRep('ventas', 'Ventas', tipo: TipoCol.dinero, sortKey: 'Ventas'),
    ColRep(
      'ventasEx',
      'Ventas sin Impuesto',
      tipo: TipoCol.dinero,
      sortKey: 'VentasEx',
    ),
    ColRep('profit', 'Utilidad', tipo: TipoCol.dinero, sortKey: 'Profit'),
  ],
  defs: const [
    DefParam('NumeroCuenta', 'Número de cuenta', TipoParam.texto),
    DefParam('Apellidos', 'Apellidos', TipoParam.texto),
    DefParam('Nombres', 'Nombres', TipoParam.texto),
    DefParam('FechaTransaccion', 'Fecha transacción', TipoParam.fecha),
  ],
  opsFecha: const ['>=', '<='],
  permiteOr: false,
  sortInicial: 'Ventas',
  descInicial: true,
  exportaTodo: false,
  consultar: (ref, q) => ref.read(reportesRepositoryProvider).mejoresClientes({
    'pageNumber': q.pagina,
    'pageSize': q.tamano,
    'sortField': q.sortField,
    'sortDirection': q.desc ? 'desc' : 'asc',
    'filters': _filtros(
      q,
      conJoin: false,
      valor: (p) => p.def.tipo == TipoParam.fecha
          ? '${p.valor.replaceAll('-', '')} ${p.op == '>=' ? '00:00:00' : '23:59:59'}'
          : p.valor.trim(),
    ),
  }),
  tarjetas: const [
    TarjetaRep('Ventas', 'ventas', TipoCol.dinero),
    TarjetaRep('Cantidad', 'cantidad', TipoCol.numero),
    TarjetaRep('Ventas sin Impuesto', 'ventasEx', TipoCol.dinero),
    TarjetaRep('Utilidad', 'profit', TipoCol.dinero),
  ],
);

class ReporteMejoresClientesPage extends StatelessWidget {
  const ReporteMejoresClientesPage({super.key});
  @override
  Widget build(BuildContext context) => ReportePagina(config: _mejores);
}
