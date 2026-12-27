import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/inventario/importar_excel.dart';
import 'api_base.dart';

double? _n(dynamic v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

/// Fila del listado de hojas de inventario físico.
class HojaItem {
  const HojaItem({
    required this.id,
    required this.referencia,
    this.descripcion,
    required this.estado,
    this.creada,
    this.calculada,
    this.cerrada,
    required this.lineas,
  });
  factory HojaItem.fromJson(Map<String, dynamic> j) => HojaItem(
    id: entero(j['id']),
    referencia: texto(j['referencia']),
    descripcion: j['descripcion'] as String?,
    estado: estadoLabel(j['estado']),
    creada: j['creada'] as String?,
    calculada: j['calculada'] as String?,
    cerrada: j['cerrada'] as String?,
    lineas: entero(j['cantidadLineas']),
  );
  final int id, lineas;
  final String referencia, estado;
  final String? descripcion, creada, calculada, cerrada;
}

/// Normaliza el estado como `estadoLabel` de la web.
String estadoLabel(dynamic e) {
  final n = '${e ?? ''}'.trim().toLowerCase();
  if (n.startsWith('abiert')) return 'Abierta';
  if (n.startsWith('calculad')) return 'Calculada';
  if (n.startsWith('cerrad')) return 'Cerrada';
  return '${e ?? ''}';
}

class LineaInv {
  LineaInv({
    required this.articuloId,
    required this.codigo,
    required this.descripcion,
    this.departamento,
    this.categoria,
    this.localizacion,
    this.conteo,
    this.esperado,
    this.costo,
    this.delta,
    this.porcentajeDelta,
  });
  factory LineaInv.fromJson(Map<String, dynamic> j) => LineaInv(
    articuloId: entero(j['articuloId']),
    codigo: texto(j['codigo']),
    descripcion: texto(j['descripcion']),
    departamento: j['departamento'] as String?,
    categoria: j['categoria'] as String?,
    localizacion: j['localizacion'] as String?,
    conteo: _n(j['conteo']),
    esperado: _n(j['esperado']),
    costo: _n(j['costo']),
    delta: _n(j['delta']),
    porcentajeDelta: _n(j['porcentajeDelta']),
  );
  final int articuloId;
  final String codigo, descripcion;
  final String? departamento, categoria, localizacion;

  /// `null` = pendiente de conteo; 0 es un conteo explícito válido.
  double? conteo;
  final double? esperado, costo, delta, porcentajeDelta;
}

class ResumenInv {
  const ResumenInv(this.m);
  final Map<String, dynamic> m;
  double? v(String k) => _n(m[k]);
}

class HojaInv {
  const HojaInv({
    required this.id,
    required this.referencia,
    this.descripcion,
    required this.estado,
    this.creada,
    this.calculada,
    this.cerrada,
    required this.version,
    required this.lineas,
    this.resumen,
  });
  factory HojaInv.fromJson(Map<String, dynamic> j) => HojaInv(
    id: entero(j['id']),
    referencia: texto(j['referencia']),
    descripcion: j['descripcion'] as String?,
    estado: estadoLabel(j['estado']),
    creada: j['creada'] as String?,
    calculada: j['calculada'] as String?,
    cerrada: j['cerrada'] as String?,
    version: entero(j['version']),
    lineas: (j['lineas'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => LineaInv.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
    resumen: j['resumen'] is Map
        ? ResumenInv(Map<String, dynamic>.from(j['resumen'] as Map))
        : null,
  );
  final int id, version;
  final String referencia, estado;
  final String? descripcion, creada, calculada, cerrada;
  final List<LineaInv> lineas;
  final ResumenInv? resumen;
}

class InventarioFisicoRepository extends ApiBase {
  InventarioFisicoRepository(super.dio);

  static const _base = '/inventarios-fisicos';

  Future<Pagina<HojaItem>> hojas({required int pagina, String? filtro}) =>
      listado(
        _base,
        HojaItem.fromJson,
        pagina: pagina,
        tamano: 20,
        filtro: filtro,
        fallo: 'No fue posible obtener las hojas de inventario.',
      );

  Future<HojaInv> _hoja(Future<dynamic> Function() op, String fallo) =>
      llamar(() async {
        final r = await op();
        final m = mapa(r.data, fallo);
        final d = m['data'];
        if (d is! Map) throw ApiException(fallo);
        return HojaInv.fromJson(Map<String, dynamic>.from(d));
      }, fallo);

  Future<HojaInv> obtener(int id) => _hoja(
    () => dio.get<dynamic>('$_base/$id'),
    'No fue posible obtener la hoja de inventario.',
  );

  Map<String, dynamic> _cuerpo(
    String referencia,
    String? descripcion,
    int version,
    List<LineaInv> lineas,
  ) => {
    'referencia': referencia,
    'descripcion': descripcion,
    'version': version,
    'lineas': [
      for (final l in lineas) {'articuloId': l.articuloId, 'conteo': l.conteo},
    ],
  };

  Future<HojaInv> crear(String ref, String? desc, List<LineaInv> lineas) =>
      _hoja(
        () => dio.post<dynamic>(_base, data: _cuerpo(ref, desc, 0, lineas)),
        'No fue posible guardar la hoja.',
      );

  Future<HojaInv> guardar(
    int id,
    String ref,
    String? desc,
    int version,
    List<LineaInv> lineas,
  ) => _hoja(
    () => dio.put<dynamic>(
      '$_base/$id',
      data: _cuerpo(ref, desc, version, lineas),
    ),
    'No fue posible guardar la hoja.',
  );

  Future<HojaInv> calcular(int id, int version) => _hoja(
    () => dio.post<dynamic>('$_base/$id/calcular', data: {'version': version}),
    'No fue posible calcular la hoja.',
  );

  Future<HojaInv> recontar(int id, int version) => _hoja(
    () => dio.post<dynamic>('$_base/$id/recontar', data: {'version': version}),
    'No fue posible volver a contar la hoja.',
  );

  Future<HojaInv> aplicar(int id, int version) => _hoja(
    () => dio.post<dynamic>('$_base/$id/aplicar', data: {'version': version}),
    'No fue posible aplicar el inventario.',
  );

  /// `POST /inventarios-fisicos/resolver-lineas`: valida y resuelve códigos contra el catálogo
  /// (solo lectura). Devuelve las líneas resueltas o los errores por fila.
  Future<({List<LineaInv> lineas, List<ErrorImport> errores})> resolverLineas(
    List<FilaImport> filas,
  ) => llamar(() async {
    final r = await dio.post<dynamic>(
      '$_base/resolver-lineas',
      data: {
        'lineas': [
          for (final f in filas)
            {'fila': f.fila, 'codigo': f.codigo, 'conteo': f.conteo},
        ],
      },
    );
    final m = mapa(r.data, 'No fue posible validar el archivo.');
    final d = m['data'];
    if (d is! Map) throw ApiException('No fue posible validar el archivo.');
    return (
      lineas: (d['lineas'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => LineaInv.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      errores: (d['errores'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (e) => ErrorImport(
              entero(e['fila']),
              e['codigo'] as String?,
              texto(e['mensaje']),
            ),
          )
          .toList(),
    );
  }, 'No fue posible validar el archivo.');

  /// `GET /Articulos/ObtenerArticuloPOS/{codigo}`: id, código y descripción.
  Future<({int id, String codigo, String descripcion})> articuloPorCodigo(
    String codigo,
  ) => llamar(() async {
    final r = await dio.get<dynamic>(
      '/Articulos/ObtenerArticuloPOS/${Uri.encodeComponent(codigo)}',
    );
    final m = mapa(r.data, 'No fue posible obtener el artículo.');
    final d = m['data'];
    if (d is! Map) throw ApiException('No fue posible obtener el artículo.');
    return (
      id: entero(d['id']),
      codigo: texto(d['codigo']),
      descripcion: texto(d['descripcion']),
    );
  }, 'No fue posible obtener el artículo.');
}

final inventarioFisicoRepositoryProvider = Provider<InventarioFisicoRepository>(
  (ref) => InventarioFisicoRepository(ref.watch(dioProvider)),
);
