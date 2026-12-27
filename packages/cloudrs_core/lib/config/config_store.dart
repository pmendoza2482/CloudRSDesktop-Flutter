import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:cloudrs_core/config/app_config.dart';

/// Persistencia de [AppConfig] en disco.
///
/// Ubicación preferida: `%PROGRAMDATA%\CloudRS\POS\config.json` (compartida por
/// todos los usuarios de la PC). Si esa carpeta no es escribible (instalación sin
/// permisos), se usa `%LOCALAPPDATA%\CloudRS\POS\config.json` como respaldo.
/// Al leer se busca en el mismo orden.
class ConfigStore {
  ConfigStore({List<Directory>? directorios})
    : _directorios = directorios ?? _porDefecto();

  final List<Directory> _directorios;

  /// Carpetas candidatas (la primera escribible se usa también para datos locales del POS).
  List<Directory> get directorios => _directorios;

  static const _archivo = 'config.json';

  static List<Directory> _porDefecto() {
    final env = Platform.environment;
    return [
      if (env['PROGRAMDATA'] != null)
        Directory(p.join(env['PROGRAMDATA']!, 'CloudRS', 'POS')),
      if (env['LOCALAPPDATA'] != null)
        Directory(p.join(env['LOCALAPPDATA']!, 'CloudRS', 'POS')),
    ];
  }

  /// Ruta del archivo realmente usado (para mostrarla en soporte).
  String? ultimaRuta;

  Future<AppConfig> cargar() async {
    for (final dir in _directorios) {
      final f = File(p.join(dir.path, _archivo));
      try {
        if (await f.exists()) {
          final json = jsonDecode(await f.readAsString());
          if (json is Map<String, dynamic>) {
            ultimaRuta = f.path;
            return AppConfig.fromJson(json);
          }
        }
      } catch (_) {
        // Archivo corrupto o ilegible: se ignora y se prueba la siguiente ubicación.
      }
    }
    return const AppConfig();
  }

  /// Escritura atómica (archivo temporal + rename) para no dejar JSON a medias.
  Future<void> guardar(AppConfig config) async {
    Object? ultimoError;
    for (final dir in _directorios) {
      try {
        await dir.create(recursive: true);
        final destino = File(p.join(dir.path, _archivo));
        final tmp = File('${destino.path}.tmp');
        await tmp.writeAsString(
          const JsonEncoder.withIndent('  ').convert(config.toJson()),
          flush: true,
        );
        await tmp.rename(destino.path);
        ultimaRuta = destino.path;
        return;
      } catch (e) {
        ultimoError = e;
      }
    }
    throw FileSystemException(
      'No fue posible guardar la configuración: $ultimoError',
    );
  }
}
