import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'catalogos_repository.dart' show Pagina;

class UsuarioSeg {
  const UsuarioSeg({
    required this.id,
    required this.login,
    required this.nombres,
    required this.apellidos,
    this.telefono,
    required this.nivel,
  });
  factory UsuarioSeg.fromJson(Map<String, dynamic> j) => UsuarioSeg(
    id: (j['id'] as num?)?.toInt() ?? 0,
    login: '${j['login'] ?? ''}',
    nombres: '${j['nombres'] ?? ''}',
    apellidos: '${j['apellidos'] ?? ''}',
    telefono: j['telefono'] as String?,
    nivel: (j['nivelSeguridad'] as num?)?.toInt() ?? 0,
  );
  final int id, nivel;
  final String login, nombres, apellidos;
  final String? telefono;
}

class NivelSeg {
  const NivelSeg(this.nivel, [this.nombre]);
  final int nivel;
  final String? nombre;
  String get etiqueta =>
      (nombre != null && nombre!.trim().isNotEmpty) ? nombre! : 'Nivel $nivel';
}

class PermisoCat {
  const PermisoCat({
    required this.codigo,
    this.nombre,
    this.descripcion,
    this.modulo,
    this.activo = true,
  });
  final String codigo;
  final String? nombre, descripcion, modulo;
  final bool activo;
}

/// Seguridad > Usuarios y Permisos por nivel (`UsuariosService` + `SeguridadService`).
class SeguridadAdminRepository {
  SeguridadAdminRepository(this._dio);
  final Dio _dio;

  /// Mensaje de un error HTTP como en la web: `message` (+ detalle de `errors`) del backend,
  /// `errors`/`title` de un ValidationProblemDetails, o el texto por [defaults] según el código.
  static String mensajeError(
    DioException e, {
    Map<int, String> defaults = const {},
    String fallback = 'No fue posible completar la operación.',
  }) {
    final r = e.response;
    if (r == null) {
      return 'Problema de conexión. Verifica tu red e inténtalo de nuevo.';
    }
    final b = r.data;
    List<String> detalle(dynamic er) => er is List
        ? er.map((x) => '$x').toList()
        : er is Map
        ? er.values.expand((v) => v is List ? v : [v]).map((x) => '$x').toList()
        : <String>[];
    if (b is Map) {
      final msg = b['message'];
      if (msg != null && '$msg'.isNotEmpty) {
        final d = detalle(b['errors']);
        return d.isEmpty ? '$msg' : '$msg\n\n${d.join('\n')}';
      }
      final d = detalle(b['errors']);
      if (d.isNotEmpty) return d.join('\n');
      if (b['title'] != null) return '${b['title']}';
    }
    return defaults[r.statusCode] ?? fallback;
  }

  Future<T> _llamar<T>(
    Future<T> Function() op, {
    Map<int, String> defaults = const {},
    String fallback = 'No fue posible completar la operación.',
  }) async {
    try {
      return await op();
    } on DioException catch (e) {
      throw ApiException(
        mensajeError(e, defaults: defaults, fallback: fallback),
        statusCode: e.response?.statusCode,
      );
    }
  }

  // ---- niveles y catálogo
  Future<List<NivelSeg>> niveles() async {
    try {
      final r = await _dio.get<dynamic>('/seguridad/niveles');
      final d = r.data is Map ? (r.data as Map)['data'] : null;
      if (d is List) {
        return d.map((e) {
          if (e is Map) {
            final n = e['nivel'] ?? e['id'];
            return NivelSeg(
              n is num ? n.toInt() : 0,
              (e['nombre'] ?? e['descripcion']) as String?,
            );
          }
          return NivelSeg(e is num ? e.toInt() : 0);
        }).toList();
      }
    } catch (_) {}
    return [for (var i = 0; i <= 5; i++) NivelSeg(i)];
  }

  Future<List<PermisoCat>> catalogo() => _llamar(
    () async {
      final r = await _dio.get<dynamic>('/seguridad/permisos');
      final d = r.data is Map ? (r.data as Map)['data'] : null;
      if (d is! List) return <PermisoCat>[];
      return d
          .whereType<Map>()
          .map(
            (e) => PermisoCat(
              codigo: '${e['codigo']}',
              nombre: e['nombre'] as String?,
              descripcion: e['descripcion'] as String?,
              modulo: e['modulo'] as String?,
              activo: e['activo'] != false,
            ),
          )
          .toList();
    },
    defaults: {
      403: 'No tienes permiso para consultar el catálogo de permisos.',
    },
    fallback: 'No fue posible cargar el catálogo de niveles y permisos.',
  );

  Future<List<String>> permisosDeNivel(int nivel) => _llamar(
    () async {
      final r = await _dio.get<dynamic>('/seguridad/niveles/$nivel/permisos');
      final d = r.data is Map ? (r.data as Map)['data'] : null;
      final lista = d is List ? d : (d is Map ? d['permisos'] : null);
      return lista is List ? lista.map((e) => '$e').toList() : <String>[];
    },
    defaults: {
      403: 'No tienes permiso para consultar los permisos de este nivel.',
    },
    fallback: 'No fue posible cargar los permisos asignados a este nivel.',
  );

  Future<void> guardarPermisosDeNivel(
    int nivel,
    List<String> permisos,
    String nombreNivel,
  ) => _llamar(
    () => _dio.put<dynamic>(
      '/seguridad/niveles/$nivel/permisos',
      data: {'permisos': permisos},
    ),
    defaults: {
      403: 'No tienes permiso para modificar los permisos de "$nombreNivel".',
      404: 'El nivel o alguno de los permisos no existe.',
      409: 'No fue posible guardar: se perdería el último administrador del sistema.',
    },
    fallback: 'No fue posible guardar los permisos. Verifica que la API esté disponible.',
  );

  // ---- usuarios
  Future<Pagina<UsuarioSeg>> usuarios({
    required int pagina,
    int tamano = 10,
    String? filtro,
  }) => _llamar(
    () async {
      final r = await _dio.get<dynamic>(
        '/usuarios',
        queryParameters: {
          'pageNumber': pagina,
          'pageSize': tamano,
          if (filtro != null && filtro.trim().isNotEmpty)
            'filtro': filtro.trim(),
        },
      );
      final m = r.data;
      if (m is! Map || m['success'] != true) {
        throw ApiException(
          (m is Map ? m['message'] as String? : null) ??
              'No fue posible cargar los usuarios.',
        );
      }
      final d = m['data'];
      final items = d is Map
          ? (d['items'] as List? ?? const [])
                .whereType<Map>()
                .map((e) => UsuarioSeg.fromJson(Map<String, dynamic>.from(e)))
                .toList()
          : <UsuarioSeg>[];
      final total = d is Map
          ? ((d['totalItems'] as num?)?.toInt() ?? items.length)
          : 0;
      return Pagina<UsuarioSeg>(
        items: items,
        total: total,
        totalPaginas: d is Map
            ? ((d['totalPages'] as num?)?.toInt() ?? (total / tamano).ceil())
            : 1,
        paginaActual: d is Map
            ? ((d['currentPage'] as num?)?.toInt() ?? pagina)
            : pagina,
      );
    },
    defaults: {403: 'No tienes permiso para consultar usuarios.'},
    fallback: 'No fue posible cargar los usuarios. Verifica que la API esté disponible.',
  );

  Future<UsuarioSeg> usuarioPorId(int id) => _llamar(
    () async {
      final r = await _dio.get<dynamic>('/usuarios/$id');
      final m = r.data;
      if (m is! Map || m['success'] != true || m['data'] is! Map) {
        throw ApiException(
          (m is Map ? m['message'] as String? : null) ??
              'No fue posible obtener el usuario.',
        );
      }
      return UsuarioSeg.fromJson(Map<String, dynamic>.from(m['data'] as Map));
    },
    defaults: {404: 'El usuario ya no existe.'},
    fallback: 'No fue posible obtener el usuario. Verifica que la API esté disponible.',
  );

  Future<void> crearUsuario({
    required String login,
    required String nombres,
    required String apellidos,
    required String contrasena,
    String? telefono,
    required int nivel,
  }) => _llamar(
    () => _dio.post<dynamic>(
      '/usuarios',
      data: {
        'login': login,
        'nombres': nombres,
        'apellidos': apellidos,
        'contrasena': contrasena,
        'telefono': telefono,
        'nivelSeguridad': nivel,
      },
    ),
    defaults: {
      403: 'No tienes permiso para crear usuarios.',
      409: 'El login ya existe. Elige otro.',
    },
    fallback:
        'No fue posible crear el usuario. Verifica que la API esté disponible.',
  );

  /// Exactamente los 4 campos editables (no admite id ni nivel).
  Future<void> actualizarDatos(
    int id, {
    required String login,
    required String nombres,
    required String apellidos,
    String? telefono,
  }) => _llamar(
    () => _dio.put<dynamic>(
      '/usuarios/$id',
      data: {
        'login': login,
        'nombres': nombres,
        'apellidos': apellidos,
        'telefono': telefono,
      },
    ),
    defaults: {
      403: 'No tienes permiso para editar usuarios.',
      404: 'El usuario ya no existe.',
      409: 'El login ya existe o el usuario fue modificado por otra persona. Vuelve a intentarlo.',
    },
    fallback: 'No fue posible actualizar los datos del usuario.',
  );

  Future<void> actualizarNivel(int id, int nivel) => _llamar(
    () => _dio.put<dynamic>(
      '/usuarios/$id/nivel-seguridad',
      data: {'nivelSeguridad': nivel},
    ),
    defaults: {
      403: 'No tienes permiso para cambiar el nivel de seguridad.',
      404: 'El usuario ya no existe.',
      409: 'No fue posible cambiar el nivel de seguridad.',
    },
    fallback: 'No fue posible cambiar el nivel de seguridad.',
  );
}

final seguridadAdminRepositoryProvider = Provider<SeguridadAdminRepository>(
  (ref) => SeguridadAdminRepository(ref.watch(dioProvider)),
);
