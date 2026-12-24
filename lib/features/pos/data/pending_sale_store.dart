import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// Venta enviada cuyo resultado aún no está confirmado.
/// Conserva el UUID y el cuerpo EXACTO para reintentar la misma operación (idempotencia).
class VentaPendiente {
  const VentaPendiente({
    required this.usuarioId,
    required this.solicitudId,
    required this.body,
  });
  final int usuarioId;
  final String solicitudId;
  final Map<String, dynamic> body;

  Map<String, dynamic> toJson() => {
    'usuarioId': usuarioId,
    'solicitudId': solicitudId,
    'body': body,
  };

  /// null si el contenido no es coherente (mismo criterio que la web).
  static VentaPendiente? tryParse(dynamic json, int usuarioIdEsperado) {
    if (json is! Map) return null;
    final body = json['body'];
    final id = json['solicitudId'];
    if ((json['usuarioId'] as num?)?.toInt() != usuarioIdEsperado ||
        id is! String ||
        id.isEmpty ||
        body is! Map ||
        body['solicitudId'] != id) {
      return null;
    }
    return VentaPendiente(
      usuarioId: usuarioIdEsperado,
      solicitudId: id,
      body: Map<String, dynamic>.from(body),
    );
  }
}

/// Persistencia en disco de la venta pendiente (reemplaza al `sessionStorage` de la web,
/// pero sobrevive al cierre de la app: un corte de luz a mitad de cobro no pierde la venta).
class PendingSaleStore {
  PendingSaleStore(this._directorios, {this.nombre = 'venta-solicitud'});

  /// Prefijo del archivo (cada tipo de operación tiene el suyo).
  final String nombre;

  /// Mismas ubicaciones candidatas que la configuración; se usa la primera escribible.
  final List<Directory> _directorios;

  File _archivo(Directory d, int usuarioId) =>
      File(p.join(d.path, 'pendientes', '$nombre.$usuarioId.json'));

  /// `Corrupto` indica que existe un archivo ilegible (no iniciar otra venta sin revisar).
  Future<({VentaPendiente? venta, bool corrupto})> leer(int usuarioId) async {
    for (final d in _directorios) {
      final f = _archivo(d, usuarioId);
      try {
        if (!await f.exists()) continue;
        final v = VentaPendiente.tryParse(
          jsonDecode(await f.readAsString()),
          usuarioId,
        );
        return (venta: v, corrupto: v == null);
      } catch (_) {
        return (venta: null, corrupto: true);
      }
    }
    return (venta: null, corrupto: false);
  }

  /// Escritura atómica. Devuelve false si no se pudo conservar (entonces NO se debe enviar el cobro).
  Future<bool> guardar(VentaPendiente v) async {
    for (final d in _directorios) {
      try {
        final f = _archivo(d, v.usuarioId);
        await f.parent.create(recursive: true);
        final tmp = File('${f.path}.tmp');
        await tmp.writeAsString(jsonEncode(v.toJson()), flush: true);
        await tmp.rename(f.path);
        return true;
      } catch (_) {}
    }
    return false;
  }

  Future<void> borrar(int usuarioId) async {
    for (final d in _directorios) {
      try {
        final f = _archivo(d, usuarioId);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
  }
}

/// Copia local de una factura en espera que el servidor ya consumió pero cuya restauración
/// falló (equivale al `sessionStorage` de la web). Sin ella la factura se perdería.
class EsperaPendienteStore {
  EsperaPendienteStore(this._directorios);
  final List<Directory> _directorios;

  File _archivo(Directory d, int usuarioId) =>
      File(p.join(d.path, 'pendientes', 'factura-espera.$usuarioId.json'));

  Future<Map<String, dynamic>?> leer(int usuarioId) async {
    for (final d in _directorios) {
      final f = _archivo(d, usuarioId);
      try {
        if (!await f.exists()) continue;
        final j = jsonDecode(await f.readAsString());
        if (j is Map &&
            j['payload'] is String &&
            (j['payload'] as String).isNotEmpty) {
          return Map<String, dynamic>.from(j);
        }
        return null;
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  Future<void> guardar(int usuarioId, Map<String, dynamic> data) async {
    for (final d in _directorios) {
      try {
        final f = _archivo(d, usuarioId);
        await f.parent.create(recursive: true);
        final tmp = File('${f.path}.tmp');
        await tmp.writeAsString(jsonEncode(data), flush: true);
        await tmp.rename(f.path);
        return;
      } catch (_) {}
    }
  }

  Future<void> borrar(int usuarioId) async {
    for (final d in _directorios) {
      try {
        final f = _archivo(d, usuarioId);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
  }
}
