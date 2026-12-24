import 'dart:io';

import 'package:cloudrsdesktop/core/config/app_config.dart';
import 'package:cloudrsdesktop/core/config/config_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  group('AppConfig.normalizarBaseUrl', () {
    test('quita espacios y barras finales', () {
      expect(AppConfig.normalizarBaseUrl('  https://srv:7073/api// '), 'https://srv:7073/api');
    });
    test('rechaza esquemas o hosts inválidos', () {
      expect(AppConfig.normalizarBaseUrl('srv:7073/api'), '');
      expect(AppConfig.normalizarBaseUrl('ftp://srv/api'), '');
      expect(AppConfig.normalizarBaseUrl('http://'), '');
      expect(AppConfig.normalizarBaseUrl(''), '');
    });
  });

  group('ConfigStore', () {
    late Directory tmp;
    setUp(() => tmp = Directory.systemTemp.createTempSync('cloudrs_cfg'));
    tearDown(() => tmp.deleteSync(recursive: true));

    test('guarda y vuelve a cargar URL y número de caja', () async {
      final store = ConfigStore(directorios: [Directory(p.join(tmp.path, 'a'))]);
      await store.guardar(const AppConfig(baseUrl: 'https://x/api', terminalNumero: 3));
      final c = await ConfigStore(directorios: [Directory(p.join(tmp.path, 'a'))]).cargar();
      expect(c.baseUrl, 'https://x/api');
      expect(c.terminalNumero, 3);
      expect(c.completa, isTrue);
    });

    test('sin archivo devuelve configuración vacía (primer arranque)', () async {
      final c = await ConfigStore(directorios: [Directory(p.join(tmp.path, 'nada'))]).cargar();
      expect(c.completa, isFalse);
    });

    test('un JSON corrupto no rompe el arranque', () async {
      final dir = Directory(p.join(tmp.path, 'b'))..createSync();
      File(p.join(dir.path, 'config.json')).writeAsStringSync('{no es json');
      final c = await ConfigStore(directorios: [dir]).cargar();
      expect(c.completa, isFalse);
    });

    test('si la primera ubicación falla, usa la de respaldo', () async {
      // Un archivo ocupa el lugar de la carpeta -> create() falla -> cae al respaldo.
      final bloqueada = File(p.join(tmp.path, 'bloqueada'))..writeAsStringSync('x');
      final respaldo = Directory(p.join(tmp.path, 'respaldo'));
      final store = ConfigStore(directorios: [Directory(bloqueada.path), respaldo]);
      await store.guardar(const AppConfig(baseUrl: 'https://x/api', terminalNumero: 1));
      expect(File(p.join(respaldo.path, 'config.json')).existsSync(), isTrue);
    });
  });
}
