import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// Lee la primera hoja de un `.xlsx` como filas de valores (texto o número).
/// Devuelve `null` si el archivo no es un xlsx válido.
List<List<Object>>? leerXlsx(Uint8List bytes) {
  try {
    final a = ZipDecoder().decodeBytes(bytes);
    String? texto(String nombre) {
      final f = a.files.where((x) => x.name == nombre).firstOrNull;
      return f == null ? null : String.fromCharCodes(f.content);
    }

    String utf8Texto(String nombre) {
      final f = a.files.firstWhere((x) => x.name == nombre);
      return const Utf8Codec(allowMalformed: true).decode(f.content);
    }

    final compartidas = <String>[];
    if (texto('xl/sharedStrings.xml') != null) {
      final doc = XmlDocument.parse(utf8Texto('xl/sharedStrings.xml'));
      for (final si in doc.findAllElements('si')) {
        compartidas.add(si.findAllElements('t').map((t) => t.innerText).join());
      }
    }

    // Primera hoja según el libro; por omisión sheet1.xml.
    var ruta = 'xl/worksheets/sheet1.xml';
    final wb = texto('xl/workbook.xml');
    final rels = texto('xl/_rels/workbook.xml.rels');
    if (wb != null && rels != null) {
      final hoja = XmlDocument.parse(utf8Texto('xl/workbook.xml'))
          .findAllElements('sheet')
          .firstOrNull;
      final rid = hoja?.attributes
          .where((x) => x.name.local == 'id')
          .firstOrNull
          ?.value;
      final rel = XmlDocument.parse(utf8Texto('xl/_rels/workbook.xml.rels'))
          .findAllElements('Relationship')
          .where((r) => r.getAttribute('Id') == rid)
          .firstOrNull;
      final t = rel?.getAttribute('Target');
      if (t != null) ruta = t.startsWith('/') ? t.substring(1) : 'xl/$t';
    }
    if (a.files.where((x) => x.name == ruta).isEmpty) return null;

    int col(String ref) {
      var n = 0;
      for (final c in ref.codeUnits) {
        if (c >= 65 && c <= 90) {
          n = n * 26 + (c - 64);
        } else if (c >= 97 && c <= 122) {
          n = n * 26 + (c - 96);
        } else {
          break;
        }
      }
      return n - 1;
    }

    final filas = <List<Object>>[];
    for (final row in XmlDocument.parse(
      utf8Texto(ruta),
    ).findAllElements('row')) {
      final r = int.tryParse(row.getAttribute('r') ?? '') ?? filas.length + 1;
      while (filas.length < r - 1) {
        filas.add([]);
      }
      final celdas = <int, Object>{};
      for (final c in row.findElements('c')) {
        final ref = c.getAttribute('r') ?? '';
        final t = c.getAttribute('t');
        Object v = '';
        if (t == 'inlineStr') {
          v = c.findAllElements('t').map((x) => x.innerText).join();
        } else {
          final raw = c.getElement('v')?.innerText ?? '';
          if (t == 's') {
            final i = int.tryParse(raw) ?? -1;
            v = i >= 0 && i < compartidas.length ? compartidas[i] : '';
          } else if (t == 'str' || t == 'b' || t == 'e') {
            v = raw;
          } else {
            v = num.tryParse(raw) ?? raw;
          }
        }
        celdas[col(ref)] = v;
      }
      final max = celdas.keys.fold<int>(-1, (p, e) => e > p ? e : p);
      filas.add([for (var i = 0; i <= max; i++) celdas[i] ?? '']);
    }
    return filas;
  } catch (_) {
    return null;
  }
}
