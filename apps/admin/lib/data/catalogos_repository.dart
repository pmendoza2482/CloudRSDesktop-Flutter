import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/providers.dart';

import 'api_base.dart';
export 'api_base.dart' show Pagina;

import 'package:flutter_riverpod/flutter_riverpod.dart';

// ------------------------------------------------------------------ modelos

class Impuesto {
  const Impuesto({
    required this.id,
    required this.codigo,
    required this.descripcion,
    required this.porcentaje,
  });
  factory Impuesto.fromJson(Map<String, dynamic> j) => Impuesto(
    id: entero(j['id']),
    codigo: texto(j['codigo']),
    descripcion: texto(j['descripcion']),
    porcentaje: (j['porcentaje'] as num?)?.toDouble() ?? 0,
  );
  final int id;
  final String codigo, descripcion;
  final double porcentaje;
}

class FormaPago {
  const FormaPago({
    required this.id,
    required this.codigo,
    required this.descripcion,
    required this.orden,
    required this.mostrarEnPos,
    required this.mostrarEnWeb,
    required this.esCredito,
  });
  factory FormaPago.fromJson(Map<String, dynamic> j) => FormaPago(
    id: entero(j['id']),
    codigo: texto(j['codigo']),
    descripcion: texto(j['descripcion']),
    orden: entero(j['ordenVisualizacion']),
    mostrarEnPos: booleano(j['mostrarEnPos']),
    mostrarEnWeb: booleano(j['mostrarEnWeb']),
    esCredito: booleano(j['esCredito']),
  );
  final int id, orden;
  final String codigo, descripcion;
  final bool mostrarEnPos, mostrarEnWeb, esCredito;
}

class FlujoCajaTipo {
  const FlujoCajaTipo({
    required this.id,
    required this.codigo,
    required this.descripcion,
    required this.tipo,
    required this.tipoDescripcion,
  });
  factory FlujoCajaTipo.fromJson(Map<String, dynamic> j) => FlujoCajaTipo(
    id: entero(j['id']),
    codigo: texto(j['codigo']),
    descripcion: texto(j['descripcion']),
    tipo: entero(j['tipo'], 1),
    tipoDescripcion: texto(j['tipoDescripcion']),
  );
  final int id, tipo;
  final String codigo, descripcion, tipoDescripcion;
}

class TerminalItem {
  const TerminalItem({
    required this.id,
    required this.numero,
    required this.descripcion,
    required this.impresora1,
    required this.impresora2,
  });
  factory TerminalItem.fromJson(Map<String, dynamic> j) => TerminalItem(
    id: entero(j['id']),
    numero: entero(j['numero']),
    descripcion: texto(j['descripcion']),
    impresora1: booleano(j['impresora1']),
    impresora2: booleano(j['impresora2']),
  );
  final int id, numero;
  final String descripcion;
  final bool impresora1, impresora2;
}

/// Configuración completa de una terminal (`TerminalPosDto` + número y descripción).
class TerminalDatos {
  const TerminalDatos({
    this.numero = 0,
    this.descripcion = '',
    this.recibo1Id = 0,
    this.impresora1Nombre = '',
    this.impresora1Opciones = 0,
    this.impresora1Driver = false,
    this.recibo2Id = 0,
    this.impresora2Nombre = '',
    this.impresora2Opciones = 0,
    this.impresora2Driver = false,
  });

  factory TerminalDatos.fromPos(
    Map<String, dynamic> j, {
    required int numero,
    required String descripcion,
  }) => TerminalDatos(
    numero: numero,
    descripcion: descripcion,
    recibo1Id: entero(j['recibo1Id']),
    impresora1Nombre: texto(j['impresora1Nombre']),
    impresora1Opciones: entero(j['impresora1Opciones']),
    impresora1Driver: j['impresora1Driver'] == true,
    recibo2Id: entero(j['recibo2Id']),
    impresora2Nombre: texto(j['impresora2Nombre']),
    impresora2Opciones: entero(j['impresora2Opciones']),
    impresora2Driver: j['impresora2Driver'] == true,
  );

  final int numero,
      recibo1Id,
      impresora1Opciones,
      recibo2Id,
      impresora2Opciones;
  final String descripcion, impresora1Nombre, impresora2Nombre;
  final bool impresora1Driver, impresora2Driver;

  Map<String, dynamic> toJson(String modificadoPor) => {
    'numero': numero,
    'descripcion': descripcion,
    'recibo1Id': recibo1Id,
    'impresora1Nombre': impresora1Nombre,
    'impresora1Opciones': impresora1Opciones,
    'impresora1Driver': impresora1Driver,
    'recibo2Id': recibo2Id,
    'impresora2Nombre': impresora2Nombre,
    'impresora2Opciones': impresora2Opciones,
    'impresora2Driver': impresora2Driver,
    'modificadoPor': modificadoPor,
  };
}

class ArticuloMensaje {
  const ArticuloMensaje({
    required this.id,
    required this.titulo,
    required this.mensaje,
    this.fechaCreacion,
    this.fechaModificacion,
    this.modificadoPor,
  });
  factory ArticuloMensaje.fromJson(Map<String, dynamic> j) => ArticuloMensaje(
    id: entero(j['id']),
    titulo: texto(j['titulo']),
    mensaje: texto(j['mensaje']),
    fechaCreacion: DateTime.tryParse(texto(j['fechaCreacion'])),
    fechaModificacion: DateTime.tryParse(texto(j['fechaModificacion'])),
    modificadoPor: j['modificadoPor'] as String?,
  );
  final int id;
  final String titulo, mensaje;
  final DateTime? fechaCreacion, fechaModificacion;
  final String? modificadoPor;
}

class Departamento {
  const Departamento({
    required this.id,
    required this.codigo,
    required this.nombre,
  });
  factory Departamento.fromJson(Map<String, dynamic> j) => Departamento(
    id: entero(j['id']),
    codigo: texto(j['codigo']),
    nombre: texto(j['nombre']),
  );
  final int id;
  final String codigo, nombre;
}

typedef Categoria = Departamento;

// --------------------------------------------------------------- repositorio

/// Acceso a la API de los catálogos simples (Impuestos, Formas de pago, Flujo de caja tipos,
/// Terminales, Mensajes de artículo y Departamentos/Categorías).
class CatalogosRepository extends ApiBase {
  CatalogosRepository(super.dio);

  // ---- impuestos
  Future<Pagina<Impuesto>> impuestos({
    required int pagina,
    int tamano = 10,
    String? filtro,
  }) => listado(
    '/Impuestos/ObtenerImpuestos',
    Impuesto.fromJson,
    pagina: pagina,
    tamano: tamano,
    filtro: filtro,
    fallo: 'No fue posible cargar los impuestos.',
  );

  Future<String> crearImpuesto({
    required String codigo,
    required String descripcion,
    required double porcentaje,
    required String modificadoPor,
  }) => escribir(
    () => dio.post<dynamic>(
      '/Impuestos',
      data: {
        'codigo': codigo,
        'descripcion': descripcion,
        'porcentaje': porcentaje,
        'modificadoPor': modificadoPor,
      },
    ),
    fallo: 'No fue posible crear el impuesto.',
    ok: 'Impuesto creado exitosamente.',
  );

  Future<String> actualizarImpuesto(
    int id, {
    required String codigo,
    required String descripcion,
    required double porcentaje,
    required String modificadoPor,
  }) => escribir(
    () => dio.put<dynamic>(
      '/Impuestos/$id',
      data: {
        'id': id,
        'codigo': codigo,
        'descripcion': descripcion,
        'porcentaje': porcentaje,
        'modificadoPor': modificadoPor,
      },
    ),
    fallo: 'No fue posible actualizar el impuesto.',
    ok: 'Impuesto actualizado correctamente.',
  );

  // ---- formas de pago
  Future<Pagina<FormaPago>> formasPago({
    required int pagina,
    int tamano = 10,
    String? filtro,
  }) => listado(
    '/FormaPago/ObtenerFormasPago',
    FormaPago.fromJson,
    pagina: pagina,
    tamano: tamano,
    filtro: filtro,
    fallo: 'No fue posible cargar las formas de pago.',
  );

  Future<String> actualizarFormaPago(int id, Map<String, dynamic> dto) =>
      escribir(
        () => dio.put<dynamic>('/FormaPago/$id', data: {'id': id, ...dto}),
        fallo: 'No fue posible actualizar la forma de pago.',
        ok: 'Forma de pago actualizada correctamente.',
      );

  // ---- flujo de caja tipos
  Future<Pagina<FlujoCajaTipo>> flujoCajaTipos({
    required int pagina,
    int tamano = 10,
    String? filtro,
  }) => listado(
    '/FlujoCajaTipos',
    FlujoCajaTipo.fromJson,
    pagina: pagina,
    tamano: tamano,
    filtro: filtro,
    fallo: 'No fue posible cargar los tipos de flujo de caja.',
  );

  Future<String> crearFlujoCajaTipo({
    required String codigo,
    required String descripcion,
    required int tipo,
  }) => escribir(
    () => dio.post<dynamic>(
      '/FlujoCajaTipos',
      data: {'codigo': codigo, 'descripcion': descripcion, 'tipo': tipo},
    ),
    fallo: 'No fue posible crear el tipo de flujo de caja.',
    ok: 'Tipo de flujo de caja creado correctamente.',
  );

  Future<String> actualizarFlujoCajaTipo(
    int id, {
    required String codigo,
    required String descripcion,
    required int tipo,
  }) => escribir(
    () => dio.put<dynamic>(
      '/FlujoCajaTipos',
      data: {
        'id': id,
        'codigo': codigo,
        'descripcion': descripcion,
        'tipo': tipo,
      },
    ),
    fallo: 'No fue posible actualizar el tipo de flujo de caja.',
    ok: 'Tipo de flujo de caja actualizado correctamente.',
  );

  // ---- terminales
  Future<Pagina<TerminalItem>> terminales({
    required int pagina,
    int tamano = 10,
    String? filtro,
  }) => listado(
    '/Terminal',
    TerminalItem.fromJson,
    pagina: pagina,
    tamano: tamano,
    filtro: filtro,
    fallo: 'No fue posible cargar las terminales.',
  );

  Future<TerminalDatos> terminalPorNumero(TerminalItem t) => llamar(
    () async {
      final r = await dio.get<dynamic>(
        '/Terminal/ObtenerTerminalPOSPorNumero',
        queryParameters: {'numero': t.numero},
      );
      final m = mapa(r.data, 'No fue posible obtener la terminal.');
      final d = m['data'];
      if (d is! Map) throw ApiException('No fue posible obtener la terminal.');
      return TerminalDatos.fromPos(
        Map<String, dynamic>.from(d),
        numero: t.numero,
        descripcion: t.descripcion,
      );
    },
    'No fue posible obtener la terminal. Verifica que la API esté disponible.',
  );

  Future<String> crearTerminal(TerminalDatos t, String modificadoPor) =>
      escribir(
        () => dio.post<dynamic>('/Terminal', data: t.toJson(modificadoPor)),
        fallo: 'No fue posible crear la terminal.',
        ok: 'Terminal creada correctamente.',
      );

  Future<String> actualizarTerminal(
    int id,
    TerminalDatos t,
    String modificadoPor,
  ) => escribir(
    () => dio.put<dynamic>(
      '/Terminal',
      data: {'id': id, ...t.toJson(modificadoPor)},
    ),
    fallo: 'No fue posible actualizar la terminal.',
    ok: 'Terminal actualizada correctamente.',
  );

  // ---- mensajes de artículo
  Future<Pagina<ArticuloMensaje>> mensajes({
    required int pagina,
    int tamano = 10,
    String? filtro,
  }) => listado(
    '/ArticuloMensajes/ObtenerMensajes',
    ArticuloMensaje.fromJson,
    pagina: pagina,
    tamano: tamano,
    filtro: filtro,
    fallo: 'No fue posible cargar los mensajes de artículos.',
  );

  Future<ArticuloMensaje> mensajePorId(int id) => llamar(
    () async {
      final r = await dio.get<dynamic>('/ArticuloMensajes/$id');
      final m = mapa(r.data, 'No fue posible obtener el mensaje de artículo.');
      final d = m['data'];
      if (d is! Map) {
        throw ApiException('No fue posible obtener el mensaje de artículo.');
      }
      return ArticuloMensaje.fromJson(Map<String, dynamic>.from(d));
    },
    'No fue posible obtener el mensaje de artículo. Verifica que la API esté disponible.',
  );

  Future<String> crearMensaje({
    required String titulo,
    required String mensaje,
    required String modificadoPor,
  }) => escribir(
    () => dio.post<dynamic>(
      '/ArticuloMensajes/Crear',
      data: {
        'titulo': titulo,
        'mensaje': mensaje,
        'modificadoPor': modificadoPor,
      },
    ),
    fallo: 'No fue posible crear el mensaje de artículo.',
    ok: 'Mensaje de artículo creado exitosamente.',
  );

  Future<String> actualizarMensaje(
    int id, {
    required String titulo,
    required String mensaje,
    required String modificadoPor,
  }) => escribir(
    () => dio.put<dynamic>(
      '/ArticuloMensajes/Editar/$id',
      data: {
        'id': id,
        'titulo': titulo,
        'mensaje': mensaje,
        'modificadoPor': modificadoPor,
      },
    ),
    fallo: 'No fue posible actualizar el mensaje de artículo.',
    ok: 'Mensaje de artículo actualizado correctamente.',
  );

  Future<String> eliminarMensaje(int id) => escribir(
    () => dio.delete<dynamic>('/ArticuloMensajes/Eliminar/$id'),
    fallo: 'No fue posible eliminar el mensaje de artículo.',
    ok: 'Mensaje de artículo eliminado correctamente.',
  );

  // ---- departamentos y categorías
  Future<Pagina<Departamento>> departamentos({
    required int pagina,
    int tamano = 10,
  }) => listado(
    '/Departamentos/ObtenerDepartamentos',
    Departamento.fromJson,
    pagina: pagina,
    tamano: tamano,
    fallo: 'No fue posible cargar los departamentos.',
  );

  Future<String> crearDepartamento({
    required String codigo,
    required String nombre,
    required String modificadoPor,
  }) => escribir(
    () => dio.post<dynamic>(
      '/Departamentos/CrearDepartamento',
      data: {
        'codigo': codigo,
        'nombre': nombre,
        'modificadoPor': modificadoPor,
      },
    ),
    fallo: 'No fue posible crear el departamento.',
    ok: 'Departamento creado correctamente.',
  );

  Future<Pagina<Categoria>> categorias(
    int departamentoId, {
    required int pagina,
    int tamano = 10,
  }) => listado(
    '/Categorias/CategoriasPorDepartamentoPaginado',
    Departamento.fromJson,
    pagina: pagina,
    tamano: tamano,
    extra: {'departamentoId': departamentoId},
    fallo: 'No fue posible cargar las categorías.',
  );

  Future<String> crearCategoria({
    required String codigo,
    required String nombre,
    required int departamentoId,
    required String modificadoPor,
  }) => escribir(
    () => dio.post<dynamic>(
      '/Categorias/Crear',
      data: {
        'codigo': codigo,
        'nombre': nombre,
        'departamentoId': departamentoId,
        'modificadoPor': modificadoPor,
      },
    ),
    fallo: 'No fue posible crear la categoría.',
    ok: 'Categoría creada correctamente.',
  );
}

final catalogosRepositoryProvider = Provider<CatalogosRepository>(
  (ref) => CatalogosRepository(ref.watch(dioProvider)),
);
