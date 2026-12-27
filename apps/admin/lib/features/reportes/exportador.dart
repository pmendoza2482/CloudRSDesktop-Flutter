import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../data/formato.dart';
import 'reporte_modelo.dart';

/// Contenido de una exportación (Excel / PDF / impresión) de un reporte tabular.
class DocReporte {
  const DocReporte({
    required this.titulo,
    required this.columnas,
    required this.filas,
    this.filtros = '',
    this.totales,
    this.nombreArchivo = 'Reporte',
  });
  final String titulo, filtros, nombreArchivo;
  final List<ColRep> columnas;
  final List<Map<String, dynamic>> filas;

  /// Fila de totales por clave de columna; la etiqueta "Total" va en la columna anterior.
  final Map<String, dynamic>? totales;

  String get generado => 'Generado en ${fechaHoraPlana(DateTime.now())}';

  int get _primeraColTotal {
    if (totales == null) return -1;
    return columnas.indexWhere((c) => totales!.containsKey(c.key));
  }

  /// Texto de la fila de totales, o `null` si no hay.
  List<String>? filaTotalesTexto() {
    final t = totales;
    if (t == null) return null;
    final ini = _primeraColTotal;
    return [
      for (var i = 0; i < columnas.length; i++)
        if (t.containsKey(columnas[i].key))
          formatearCelda(columnas[i], t[columnas[i].key])
        else if (i == ini - 1)
          'Total'
        else
          '',
    ];
  }
}

String _marca() {
  final n = DateTime.now();
  String d(int v) => v.toString().padLeft(2, '0');
  return '${n.year}-${d(n.month)}-${d(n.day)}_${d(n.hour)}${d(n.minute)}${d(n.second)}';
}

String _escXml(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

String _colLetra(int i) {
  var n = i + 1;
  var s = '';
  while (n > 0) {
    final r = (n - 1) % 26;
    s = String.fromCharCode(65 + r) + s;
    n = (n - 1) ~/ 26;
  }
  return s;
}

// Índices de estilo (ver `_estilosXml`).
const _sTitulo = 1, _sGris = 2, _sEnc = 3, _sTexto = 4;
const _sDinero = 5, _sNumero = 6, _sEntero = 7, _sPct = 8, _sTextoB = 9;
const _sTextoLibre = 14;
const _sDineroB = 10, _sNumeroB = 11, _sEnteroB = 12, _sPctB = 13;

const _estilosXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
<numFmts count="2"><numFmt numFmtId="164" formatCode="&quot;L&quot; #,##0.00"/><numFmt numFmtId="165" formatCode="0.00&quot;%&quot;"/></numFmts>
<fonts count="4"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="16"/><name val="Calibri"/></font><font><sz val="11"/><color rgb="FF666666"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font></fonts>
<fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill><fill><patternFill patternType="solid"><fgColor rgb="FFF2F2F2"/></patternFill></fill></fills>
<borders count="2"><border><left/><right/><top/><bottom/><diagonal/></border><border><left style="thin"><color rgb="FFD9D9D9"/></left><right style="thin"><color rgb="FFD9D9D9"/></right><top style="thin"><color rgb="FFD9D9D9"/></top><bottom style="thin"><color rgb="FFD9D9D9"/></bottom><diagonal/></border></borders>
<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
<cellXfs count="15">
<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>
<xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1"/>
<xf numFmtId="0" fontId="3" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1"/>
<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1"/>
<xf numFmtId="164" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1"/>
<xf numFmtId="4" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1"/>
<xf numFmtId="1" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1"/>
<xf numFmtId="165" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1"/>
<xf numFmtId="0" fontId="3" fillId="0" borderId="1" xfId="0" applyFont="1" applyBorder="1"/>
<xf numFmtId="164" fontId="3" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyBorder="1"/>
<xf numFmtId="4" fontId="3" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyBorder="1"/>
<xf numFmtId="1" fontId="3" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyBorder="1"/>
<xf numFmtId="165" fontId="3" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyBorder="1"/>
<xf numFmtId="49" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>
</cellXfs>
</styleSheet>''';

/// Genera el `.xlsx` (hoja "Reporte") con título, filtros, encabezado, datos y total.
Uint8List construirXlsx(DocReporte d) {
  final filas = StringBuffer();
  var r = 0;
  final ncols = d.columnas.length;

  String texto(int col, int row, String v, int s) =>
      '<c r="${_colLetra(col)}$row" s="$s" t="inlineStr"><is><t xml:space="preserve">${_escXml(v)}</t></is></c>';
  String numero(int col, int row, double v, int s) =>
      '<c r="${_colLetra(col)}$row" s="$s"><v>$v</v></c>';

  void fila(List<String> celdas) {
    r++;
    filas.write('<row r="$r">${celdas.join()}</row>');
  }

  fila([texto(0, 1, d.titulo, _sTitulo)]);
  fila([texto(0, 2, d.generado, _sGris)]);
  fila([texto(0, 3, d.filtros, _sGris)]);
  r++; // fila vacía
  fila([
    for (var i = 0; i < ncols; i++) texto(i, r + 1, d.columnas[i].label, _sEnc),
  ]);

  int estilo(ColRep c, bool negrita) => switch (c.tipo) {
    TipoCol.dinero => negrita ? _sDineroB : _sDinero,
    TipoCol.numero => negrita ? _sNumeroB : _sNumero,
    TipoCol.entero => negrita ? _sEnteroB : _sEntero,
    TipoCol.porcentaje || TipoCol.fraccion => negrita ? _sPctB : _sPct,
    _ => negrita ? _sTextoB : _sTexto,
  };

  String celda(ColRep c, int col, int row, dynamic v, bool negrita) {
    final s = estilo(c, negrita);
    switch (c.tipo) {
      case TipoCol.dinero ||
          TipoCol.numero ||
          TipoCol.entero ||
          TipoCol.porcentaje:
        final n = numeroDe(v);
        return n == null ? texto(col, row, '', s) : numero(col, row, n, s);
      case TipoCol.fraccion:
        final n = numeroDe(v);
        return n == null
            ? texto(col, row, '', s)
            : numero(col, row, n * 100, s);
      default:
        return texto(col, row, formatearCelda(c, v), s);
    }
  }

  for (final f in d.filas) {
    final row = r + 1;
    fila([
      for (var i = 0; i < ncols; i++)
        celda(d.columnas[i], i, row, f[d.columnas[i].key], false),
    ]);
  }

  final t = d.totales;
  if (t != null) {
    final row = r + 1;
    final ini = d.columnas.indexWhere((c) => t.containsKey(c.key));
    fila([
      for (var i = 0; i < ncols; i++)
        if (t.containsKey(d.columnas[i].key))
          celda(d.columnas[i], i, row, t[d.columnas[i].key], true)
        else
          texto(i, row, i == ini - 1 ? 'Total' : '', _sTextoB),
    ]);
  }

  final cols = StringBuffer('<cols>');
  for (var i = 0; i < ncols; i++) {
    final c = d.columnas[i];
    final base = c.label.length + 2;
    final w = c.derecha ? (base < 14 ? 14 : base) : (base < 20 ? 20 : base);
    cols.write(
      '<col min="${i + 1}" max="${i + 1}" width="$w" customWidth="1"/>',
    );
  }
  cols.write('</cols>');
  final ult = _colLetra(ncols - 1);
  final merges = ncols > 1
      ? '<mergeCells count="3"><mergeCell ref="A1:${ult}1"/><mergeCell ref="A2:${ult}2"/><mergeCell ref="A3:${ult}3"/></mergeCells>'
      : '';

  final hoja =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '$cols<sheetData>$filas</sheetData>$merges</worksheet>';

  return _paquete(hoja);
}

/// Empaqueta una hoja (`sheet1.xml`) como libro `.xlsx`.
Uint8List _paquete(String hoja) {
  final a = Archive();
  void add(String nombre, String contenido) =>
      a.addFile(ArchiveFile.string(nombre, contenido));
  add(
    '[Content_Types].xml',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '</Types>',
  );
  add(
    '_rels/.rels',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>',
  );
  add(
    'xl/workbook.xml',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets><sheet name="Reporte" sheetId="1" r:id="rId1"/></sheets></workbook>',
  );
  add(
    'xl/_rels/workbook.xml.rels',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
        '</Relationships>',
  );
  add('xl/styles.xml', _estilosXml);
  add('xl/worksheets/sheet1.xml', hoja);
  return Uint8List.fromList(ZipEncoder().encode(a));
}

/// El PDF usa fuentes estándar (Latin-1): se sustituyen los símbolos fuera de ese rango.
String _latin(String s) => s
    .replaceAll('—', '-')
    .replaceAll('–', '-')
    .replaceAll('·', '-')
    .replaceAll('≥', '>=')
    .replaceAll('≤', '<=');

/// Segoe UI del sistema (soporta acentos y ñ); si no existe se usan las fuentes estándar.
pw.ThemeData? _temaPdf() {
  try {
    final dir = Platform.environment['WINDIR'] ?? 'C:\\Windows';
    final n = File('$dir\\Fonts\\segoeui.ttf');
    final b = File('$dir\\Fonts\\segoeuib.ttf');
    if (n.existsSync() && b.existsSync()) {
      return pw.ThemeData.withFont(
        base: pw.Font.ttf(ByteData.sublistView(n.readAsBytesSync())),
        bold: pw.Font.ttf(ByteData.sublistView(b.readAsBytesSync())),
      );
    }
  } catch (_) {}
  return null;
}

Future<Uint8List> construirPdf(DocReporte d) async {
  final tema = _temaPdf();
  final doc = pw.Document(theme: tema);
  String latin(String s) => tema == null ? _latin(s) : s;
  final enc = d.columnas.map((c) => latin(c.label.toUpperCase())).toList();
  final datos = <List<String>>[
    for (final f in d.filas)
      [for (final c in d.columnas) latin(formatearCelda(c, f[c.key]))],
  ];
  final tot = d.filaTotalesTexto();
  if (tot != null) datos.add(tot.map(latin).toList());
  final totalIdx = tot == null ? -1 : datos.length - 1;

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(24),
      build: (_) => [
        pw.Center(
          child: pw.Text(
            latin(d.titulo),
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
        ),
        pw.Center(
          child: pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 2),
            child: pw.Text(
              latin(d.generado),
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
            ),
          ),
        ),
        if (d.filtros.isNotEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 6),
            child: pw.Text(
              latin(d.filtros),
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
            ),
          ),
        pw.TableHelper.fromTextArray(
          headers: enc,
          data: datos,
          headerStyle: pw.TextStyle(
            fontSize: 7,
            fontWeight: pw.FontWeight.bold,
            color: PdfColors.white,
          ),
          headerDecoration: const pw.BoxDecoration(
            color: PdfColor.fromInt(0xFF0781CC),
          ),
          cellStyle: const pw.TextStyle(fontSize: 7),
          cellPadding: const pw.EdgeInsets.symmetric(
            horizontal: 3,
            vertical: 2,
          ),
          cellAlignments: {
            for (var i = 0; i < d.columnas.length; i++)
              i: d.columnas[i].derecha
                  ? pw.Alignment.centerRight
                  : pw.Alignment.centerLeft,
          },
          oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
          cellDecoration: (index, data, rowNum) => rowNum == totalIdx + 1
              ? const pw.BoxDecoration(color: PdfColors.grey200)
              : const pw.BoxDecoration(),
        ),
      ],
    ),
  );
  return doc.save();
}

String _carpetaDescargas() {
  final h = Platform.environment['USERPROFILE'];
  if (h != null) {
    final dir = Directory('$h\\Downloads');
    if (dir.existsSync()) return dir.path;
  }
  return Directory.systemTemp.path;
}

Future<void> _abrir(String ruta) async {
  if (Platform.isWindows) {
    await Process.run('cmd', ['/c', 'start', '', ruta]);
  }
}

/// Guarda el Excel en Descargas y lo abre. Devuelve la ruta.
Future<String> abrirEnExcel(DocReporte d) async {
  final ruta = '${_carpetaDescargas()}\\${d.nombreArchivo}_${_marca()}.xlsx';
  await File(ruta).writeAsBytes(construirXlsx(d));
  await _abrir(ruta);
  return ruta;
}

/// Genera el PDF en una carpeta temporal y lo abre en el visor predeterminado.
Future<String> abrirEnPdf(DocReporte d) async {
  final ruta =
      '${Directory.systemTemp.path}\\${d.nombreArchivo}_${_marca()}.pdf';
  await File(ruta).writeAsBytes(await construirPdf(d));
  await _abrir(ruta);
  return ruta;
}

/// Abre el cuadro de impresión del sistema con el reporte.
Future<void> imprimirReporte(DocReporte d) async {
  await Printing.layoutPdf(name: d.titulo, onLayout: (_) => construirPdf(d));
}

/// Plantilla de importación del Inventario físico: encabezado «Código / Conteo» y la columna
/// Código con formato Texto (conserva ceros iniciales).
Uint8List construirPlantillaInventario() {
  final f = StringBuffer(
    '<row r="1"><c r="A1" s="$_sEnc" t="inlineStr"><is><t>Código</t></is></c>'
    '<c r="B1" s="$_sEnc" t="inlineStr"><is><t>Conteo</t></is></c></row>',
  );
  for (var r = 2; r <= 1001; r++) {
    f.write(
      '<row r="$r"><c r="A$r" s="$_sTextoLibre" t="inlineStr"><is><t></t></is></c></row>',
    );
  }
  return _paquete(
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
    '<cols><col min="1" max="1" width="24" customWidth="1"/><col min="2" max="2" width="12" customWidth="1"/></cols>'
    '<sheetData>$f</sheetData></worksheet>',
  );
}

Future<String?> guardarPlantillaInventario() async {
  final ruta = '${_carpetaDescargas()}\\plantilla-inventario-fisico.xlsx';
  await File(ruta).writeAsBytes(construirPlantillaInventario());
  await _abrir(ruta);
  return ruta;
}
