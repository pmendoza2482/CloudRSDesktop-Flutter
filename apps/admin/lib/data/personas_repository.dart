import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_base.dart';

export 'api_base.dart' show Pagina;

/// Claves de los 15 campos personalizados (texto, número y fecha ×5) de clientes y proveedores.
const clavesTexto = [
  'textoPersonalizado1',
  'textoPersonalizado2',
  'textoPersonalizado3',
  'textoPersonalizado4',
  'textoPersonalizado5',
];
const clavesNumero = [
  'numeroPersonalizado1',
  'numeroPersonalizado2',
  'numeroPersonalizado3',
  'numeroPersonalizado4',
  'numeroPersonalizado5',
];
const clavesFecha = [
  'fechaPersonalizada1',
  'fechaPersonalizada2',
  'fechaPersonalizada3',
  'fechaPersonalizada4',
  'fechaPersonalizada5',
];

class ClienteItem {
  const ClienteItem({
    required this.id,
    required this.numeroCuenta,
    required this.nombres,
    required this.apellidos,
    required this.telefono,
  });
  factory ClienteItem.fromJson(Map<String, dynamic> j) => ClienteItem(
    id: entero(j['id']),
    numeroCuenta: texto(j['numeroCuenta']),
    nombres: texto(j['nombres']),
    apellidos: texto(j['apellidos']),
    telefono: texto(j['telefono']),
  );
  final int id;
  final String numeroCuenta, nombres, apellidos, telefono;
}

class ProveedorItem {
  const ProveedorItem({
    required this.id,
    required this.nombres,
    required this.apellidos,
    required this.telefono,
    required this.ciudad,
    required this.pais,
  });
  factory ProveedorItem.fromJson(Map<String, dynamic> j) => ProveedorItem(
    id: entero(j['id']),
    nombres: texto(j['nombres']),
    apellidos: texto(j['apellidos']),
    telefono: texto(j['telefono']),
    ciudad: texto(j['ciudad']),
    pais: texto(j['pais']),
  );
  final int id;
  final String nombres, apellidos, telefono, ciudad, pais;
}

class CreditoCliente {
  const CreditoCliente({
    required this.habilitado,
    required this.limite,
    required this.dias,
    required this.balance,
    required this.disponible,
    required this.version,
  });
  factory CreditoCliente.fromJson(Map<String, dynamic> j) => CreditoCliente(
    habilitado: booleano(j['creditoHabilitado']),
    limite: (j['limiteCredito'] as num?)?.toDouble() ?? 0,
    dias: entero(j['diasCredito'], 30),
    balance: (j['balanceCredito'] as num?)?.toDouble() ?? 0,
    disponible: (j['disponible'] as num?)?.toDouble() ?? 0,
    version: entero(j['version']),
  );
  final bool habilitado;
  final double limite, balance, disponible;
  final int dias, version;
}

class VentaCliente {
  const VentaCliente({
    required this.fecha,
    required this.transaccionId,
    required this.codigo,
    required this.descripcion,
    required this.precio,
    required this.cantidad,
  });
  factory VentaCliente.fromJson(Map<String, dynamic> j) => VentaCliente(
    fecha: DateTime.tryParse(texto(j['fecha'])),
    transaccionId: j['transaccionId'] == null
        ? null
        : entero(j['transaccionId']),
    codigo: texto(j['codigo']),
    descripcion: texto(j['descripcion']),
    precio: (j['precio'] as num?)?.toDouble() ?? 0,
    cantidad: (j['cantidad'] as num?)?.toDouble() ?? 0,
  );
  final DateTime? fecha;
  final int? transaccionId;
  final String codigo, descripcion;
  final double precio, cantidad;
}

class CuentaPendiente {
  const CuentaPendiente({
    required this.transaccionId,
    required this.vencimiento,
    required this.importe,
    required this.saldo,
  });
  factory CuentaPendiente.fromJson(Map<String, dynamic> j) => CuentaPendiente(
    transaccionId: entero(j['transaccionId']),
    vencimiento: DateTime.tryParse(texto(j['fechaVencimiento'])),
    importe: (j['importeOriginal'] as num?)?.toDouble() ?? 0,
    saldo: (j['saldoPendiente'] as num?)?.toDouble() ?? 0,
  );
  final int transaccionId;
  final DateTime? vencimiento;
  final double importe, saldo;
}

class CobroItem {
  const CobroItem({
    required this.id,
    required this.fecha,
    required this.total,
    required this.estado,
  });
  factory CobroItem.fromJson(Map<String, dynamic> j) => CobroItem(
    id: entero(j['id']),
    fecha: DateTime.tryParse(texto(j['fechaUtc'])),
    total: (j['total'] as num?)?.toDouble() ?? 0,
    estado: texto(j['estado']),
  );
  final int id;
  final DateTime? fecha;
  final double total;
  final String estado;
}

class ArticuloProveedor {
  const ArticuloProveedor({
    required this.id,
    required this.codigo,
    required this.descripcion,
    this.impuesto,
    this.costo,
  });
  factory ArticuloProveedor.fromJson(Map<String, dynamic> j) =>
      ArticuloProveedor(
        id: entero(j['id']),
        codigo: texto(j['codigo']),
        descripcion: texto(j['descripcion']),
        impuesto: (j['impuesto'] as num?)?.toDouble(),
        costo: (j['costo'] as num?)?.toDouble(),
      );
  final int id;
  final String codigo, descripcion;
  final double? impuesto, costo;
}

/// Clientes (incluido su crédito) y Proveedores. Los detalles viajan como mapa para conservar
/// los campos que la pantalla no edita al reenviar el PUT.
class PersonasRepository extends ApiBase {
  PersonasRepository(super.dio);

  // ---- clientes
  /// `GET /Clientes/ObtenerClientes`: la web admite varias formas de respuesta.
  Future<Pagina<ClienteItem>> clientes({
    required int pagina,
    int tamano = 10,
    String? filtro,
  }) => llamar(
    () async {
      final r = await dio.get<dynamic>(
        '/Clientes/ObtenerClientes',
        queryParameters: {
          'pageNumber': pagina,
          'page': pagina,
          'pageSize': tamano,
          if (filtro != null && filtro.trim().isNotEmpty)
            'filtro': filtro.trim(),
        },
      );
      final d = r.data;
      List raw = const [];
      int? total, paginas, actual;
      if (d is List) {
        raw = d;
      } else if (d is Map) {
        final env = d['data'] is Map ? d['data'] as Map : null;
        final lista = d['items'] ?? env?['items'] ?? d['result'] ?? d['value'];
        if (lista is List) raw = lista;
        total = (env?['totalItems'] ?? d['totalCount']) as int?;
        paginas = env?['totalPages'] as int?;
        actual = env?['currentPage'] as int?;
        if (d['success'] == false) {
          throw ApiException(
            texto(d['message']).isEmpty
                ? 'No fue posible cargar los clientes.'
                : texto(d['message']),
          );
        }
      }
      final items = raw
          .whereType<Map>()
          .map((e) => ClienteItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      final t = total ?? items.length;
      return Pagina<ClienteItem>(
        items: items,
        total: t,
        totalPaginas: paginas ?? (tamano > 0 ? (t / tamano).ceil() : 1),
        paginaActual: actual ?? pagina,
      );
    },
    'No fue posible cargar los clientes. Verifica que la API esté disponible.',
  );

  Future<Map<String, dynamic>> clientePorId(int id) =>
      _detalle('/Clientes/$id', 'No fue posible obtener el cliente.');

  Future<String> crearCliente(Map<String, dynamic> dto) => escribir(
    () => dio.post<dynamic>('/Clientes', data: dto),
    fallo: 'No fue posible crear el cliente.',
    ok: 'Cliente creado exitosamente.',
  );

  Future<String> actualizarCliente(int id, Map<String, dynamic> dto) =>
      escribir(
        () => dio.put<dynamic>('/Clientes/$id', data: {'id': id, ...dto}),
        fallo: 'No fue posible actualizar el cliente.',
        ok: 'Cliente actualizado correctamente.',
      );

  Future<Map<String, dynamic>> _detalle(String ruta, String fallo) =>
      llamar(() async {
        final r = await dio.get<dynamic>(ruta);
        final m = mapa(r.data, fallo);
        final d = m['data'];
        if (d is! Map) throw ApiException(fallo);
        return Map<String, dynamic>.from(d);
      }, '$fallo Verifica que la API esté disponible.');

  // ---- crédito del cliente
  Future<CreditoCliente> credito(int clienteId) => llamar(() async {
    final r = await dio.get<dynamic>('/Clientes/$clienteId/credito');
    final m = mapa(
      r.data,
      'No fue posible obtener la configuración de crédito.',
    );
    if (m['data'] is! Map) {
      throw ApiException('No fue posible obtener la configuración de crédito.');
    }
    return CreditoCliente.fromJson(Map<String, dynamic>.from(m['data'] as Map));
  }, 'No fue posible obtener la configuración de crédito.');

  Future<Pagina<CuentaPendiente>> pendientes(
    int clienteId, {
    required int pagina,
    int tamano = 10,
  }) => listado(
    '/Clientes/$clienteId/credito/pendientes',
    CuentaPendiente.fromJson,
    pagina: pagina,
    tamano: tamano,
    fallo: 'No fue posible obtener las facturas pendientes.',
  );

  Future<Pagina<CobroItem>> cobros(
    int clienteId, {
    required int pagina,
    int tamano = 10,
  }) => listado(
    '/Clientes/$clienteId/credito/cobros',
    CobroItem.fromJson,
    pagina: pagina,
    tamano: tamano,
    fallo: 'No fue posible obtener el historial de abonos.',
  );

  Future<Pagina<VentaCliente>> ventasDeCliente(
    int clienteId, {
    required int pagina,
    int tamano = 10,
  }) => listado(
    '/Transaccion/ventas-por-cliente',
    VentaCliente.fromJson,
    pagina: pagina,
    tamano: tamano,
    extra: {'clienteId': clienteId},
    fallo: 'No fue posible obtener las ventas del cliente.',
  );

  // ---- proveedores
  Future<Pagina<ProveedorItem>> proveedores({
    required int pagina,
    int tamano = 10,
    String? filtro,
  }) => listado(
    '/Proveedores',
    ProveedorItem.fromJson,
    pagina: pagina,
    tamano: tamano,
    filtro: filtro,
    fallo: 'No fue posible cargar los proveedores.',
  );

  Future<Map<String, dynamic>> proveedorPorId(int id) =>
      _detalle('/Proveedores/$id', 'No fue posible obtener el proveedor.');

  Future<String> crearProveedor(Map<String, dynamic> dto) => escribir(
    () => dio.post<dynamic>('/Proveedores', data: dto),
    fallo: 'No fue posible crear el proveedor.',
    ok: 'Proveedor creado exitosamente.',
  );

  Future<String> actualizarProveedor(int id, Map<String, dynamic> dto) =>
      escribir(
        () => dio.put<dynamic>('/Proveedores/$id', data: {'id': id, ...dto}),
        fallo: 'No fue posible actualizar el proveedor.',
        ok: 'Proveedor actualizado correctamente.',
      );

  Future<Pagina<ArticuloProveedor>> articulosDeProveedor(
    int id, {
    required int pagina,
    int tamano = 10,
    String? filtro,
  }) => listado(
    '/Proveedores/$id/articulos',
    ArticuloProveedor.fromJson,
    pagina: pagina,
    tamano: tamano,
    filtro: filtro,
    fallo: 'No fue posible cargar los artículos del proveedor.',
  );
}

final personasRepositoryProvider = Provider<PersonasRepository>(
  (ref) => PersonasRepository(ref.watch(dioProvider)),
);
