import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'cotizacion_models.dart';

/// Documento PDF de la cotización (equivale a `CotizacionDocumentoService.pdf` de la web).
/// Importes históricos del documento, sin recalcular.
class CotizacionPdf {
  static const _aviso =
      'Válida hasta el vencimiento indicado. Sujeta a disponibilidad. Este documento no acredita pago.';
  static const _encabezados = [
    'Itm',
    'Cód. Prod.',
    'Descripción Producto',
    'Cantidad',
    'Precio',
    'Descuento',
    'Imp. %',
    'Imp. Monto',
    'Importe',
  ];
  static const _negro = PdfColor.fromInt(0xFF222222);
  static const _azul = PdfColor.fromInt(0xFF2B4C9B);
  static const _margen = 28.0;

  static final _num = NumberFormat('#,##0.00', 'en_US');
  static String numero(double n) => _num.format(n);
  static String dinero(double n, String moneda) =>
      '${moneda == 'HNL' ? 'L.' : moneda} ${numero(n)}';

  /// "10 dic 2026, 9:30 p. m." — es-HN, zona de Tegucigalpa (UTC-6, sin horario de verano).
  static String fecha(String iso) {
    final t = iso.trim();
    if (t.isEmpty) return '';
    final tieneZona =
        t.endsWith('Z') || RegExp(r'[+-]\d{2}:?\d{2}$').hasMatch(t);
    final d = DateTime.tryParse(tieneZona ? t : '${t}Z');
    if (d == null) return iso;
    final l = d.toUtc().subtract(const Duration(hours: 6));
    const meses = [
      'ene',
      'feb',
      'mar',
      'abr',
      'may',
      'jun',
      'jul',
      'ago',
      'sep',
      'oct',
      'nov',
      'dic',
    ];
    final h12 = l.hour % 12 == 0 ? 12 : l.hour % 12;
    final ap = l.hour < 12 ? 'a. m.' : 'p. m.';
    return '${l.day} ${meses[l.month - 1]} ${l.year}, $h12:${l.minute.toString().padLeft(2, '0')} $ap';
  }

  static List<({String etiqueta, double total})> impuestos(Cotizacion c) {
    final grupos = <String, ({String etiqueta, double total})>{};
    for (final d in c.detalles) {
      final key = '${d.impuestoId}:${d.tasaImpuesto}';
      final prev = grupos[key];
      final tasa = d.tasaImpuesto == d.tasaImpuesto.roundToDouble()
          ? d.tasaImpuesto.toInt().toString()
          : '${d.tasaImpuesto}';
      grupos[key] = (
        etiqueta: 'Impuesto $tasa%',
        total: (prev?.total ?? 0) + d.impuesto,
      );
    }
    return grupos.values.toList();
  }

  static List<(String, String)> totales(Cotizacion c) => [
    ('Base sin impuesto (descuento aplicado)', dinero(c.subtotal, c.moneda)),
    for (final g in impuestos(c)) (g.etiqueta, dinero(g.total, c.moneda)),
    ('Impuestos', dinero(c.impuestos, c.moneda)),
    ('Descuento informativo (ya aplicado)', dinero(c.descuento, c.moneda)),
    ('TOTAL A COTIZAR', dinero(c.total, c.moneda)),
  ];

  static String informacion(Cotizacion c) =>
      'Moneda: ${c.moneda}. Precios ${c.impuestoIncluidoEnPrecio ? 'con' : 'sin'} impuesto. El precio unitario ya tiene aplicado el descuento. El importe por línea incluye impuesto.';

  static List<(String, String)> notas(Cotizacion c) => [
    ('Observaciones', c.observaciones),
    ('Condiciones', c.condiciones),
    ('Motivo de anulación', c.motivoAnulacion ?? ''),
  ].where((n) => n.$2.isNotEmpty).toList();

  static pw.Font? _fuente(String archivo) {
    final f = File(
      '${Platform.environment['WINDIR'] ?? r'C:\Windows'}\\Fonts\\$archivo',
    );
    return f.existsSync()
        ? pw.Font.ttf(ByteData.sublistView(f.readAsBytesSync()))
        : null;
  }

  static Future<Uint8List> generar(
    Cotizacion c, {
    String ciudad = 'Tegucigalpa',
  }) async {
    final normal = _fuente('arial.ttf');
    final negrita = _fuente('arialbd.ttf');
    final cursiva = _fuente('ariali.ttf');
    final marca = _fuente('georgiaz.ttf') ?? _fuente('arialbi.ttf');
    final doc = pw.Document(
      theme: normal != null && negrita != null
          ? pw.ThemeData.withFont(
              base: normal,
              bold: negrita,
              italic: cursiva ?? normal,
              boldItalic: marca ?? negrita,
            )
          : null,
    );
    pw.TextStyle ts(
      double size, {
      bool bold = false,
      bool italic = false,
      PdfColor? color,
    }) => pw.TextStyle(
      fontSize: size,
      color: color ?? const PdfColor.fromInt(0xFF111111),
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      fontStyle: italic ? pw.FontStyle.italic : pw.FontStyle.normal,
    );

    const lado = pw.BorderSide(color: _negro, width: .7);
    final todo = pw.Border.all(color: _negro, width: .7);
    final cliente = [
      c.nombreCliente,
      c.contacto,
    ].where((x) => x.isNotEmpty).join('\n');
    final ancho = PdfPageFormat.letter.width - _margen * 2;
    const anchos = <double>[18, 52, 0, 42, 48, 42, 34, 48, 54];
    final fijo = anchos.fold<double>(0, (a, b) => a + b) + anchos.length * 8;
    final carDesc = math.max(20, ((ancho - fijo) / 4.2).floor());
    final usado = c.detalles.fold<double>(
      0,
      (s, d) =>
          s + math.max(1, (d.descripcion.length / carDesc).ceil()) * 9.6 + 4,
    );
    final relleno = math.max(0.0, 285 - usado);

    pw.Widget caja(String titulo) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Padding(
          padding: const pw.EdgeInsets.only(left: 2, bottom: 2),
          child: pw.Text(
            titulo,
            style: ts(11, color: const PdfColor.fromInt(0xFF444444)),
          ),
        ),
        pw.Container(
          width: double.infinity,
          height: 52,
          padding: const pw.EdgeInsets.fromLTRB(8, 5, 8, 5),
          decoration: pw.BoxDecoration(border: todo),
          child: pw.Text(cliente, style: ts(9)),
        ),
      ],
    );

    pw.Widget celda(
      String t, {
      pw.Alignment al = pw.Alignment.centerLeft,
      double size = 8,
      bool bold = false,
    }) => pw.Container(
      alignment: al,
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: pw.Text(t, style: ts(size, bold: bold)),
    );

    final colAncho = <int, pw.TableColumnWidth>{
      for (var i = 0; i < anchos.length; i++)
        i: i == 2 ? const pw.FlexColumnWidth() : pw.FixedColumnWidth(anchos[i]),
    };
    pw.Alignment alin(int i) => i >= 3
        ? pw.Alignment.centerRight
        : (i == 0 ? pw.Alignment.center : pw.Alignment.centerLeft);

    final filasDet = <pw.TableRow>[
      pw.TableRow(
        decoration: const pw.BoxDecoration(border: pw.Border(bottom: lado)),
        children: [
          for (final h in _encabezados)
            celda(h, al: pw.Alignment.center, size: 8.5, bold: true),
        ],
      ),
      for (final d in c.detalles)
        pw.TableRow(
          verticalAlignment: pw.TableCellVerticalAlignment.top,
          children: [
            for (final e in [
              '${d.renglon}',
              d.codigo,
              d.descripcion,
              numero(d.cantidad),
              numero(d.precio),
              numero(d.descuento),
              numero(d.tasaImpuesto),
              numero(d.impuesto),
              numero(d.total),
            ].indexed)
              celda(e.$2, al: alin(e.$1)),
          ],
        ),
      if (relleno > 4)
        pw.TableRow(
          children: [
            for (var i = 0; i < anchos.length; i++)
              pw.SizedBox(height: relleno),
          ],
        ),
    ];

    final tot = totales(c);
    final pie = pw.Container(
      decoration: const pw.BoxDecoration(
        border: pw.Border(left: lado, right: lado, bottom: lado, top: lado),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            child: pw.Padding(
              padding: const pw.EdgeInsets.fromLTRB(6, 4, 6, 4),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('Aviso:', style: ts(11, italic: true)),
                  pw.SizedBox(height: 3),
                  pw.Text(_aviso, style: ts(8)),
                  pw.SizedBox(height: 3),
                  pw.Text(informacion(c), style: ts(8)),
                  for (final n in notas(c)) ...[
                    pw.SizedBox(height: 3),
                    pw.RichText(
                      text: pw.TextSpan(
                        children: [
                          pw.TextSpan(
                            text: '${n.$1}: ',
                            style: ts(8, bold: true),
                          ),
                          pw.TextSpan(text: n.$2, style: ts(8)),
                        ],
                      ),
                    ),
                  ],
                  pw.SizedBox(height: 14),
                  pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text('Firma', style: ts(8, italic: true)),
                      pw.SizedBox(width: 4),
                      pw.Container(
                        width: 150,
                        height: 10,
                        decoration: const pw.BoxDecoration(
                          border: pw.Border(bottom: lado),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          pw.Container(
            width: 205,
            decoration: const pw.BoxDecoration(border: pw.Border(left: lado)),
            child: pw.Column(
              children: [
                for (final (i, t) in tot.indexed)
                  pw.Container(
                    decoration: i == tot.length - 1
                        ? const pw.BoxDecoration(border: pw.Border(top: lado))
                        : null,
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    child: pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.center,
                      children: [
                        pw.Expanded(
                          child: pw.Text(
                            t.$1,
                            textAlign: pw.TextAlign.right,
                            style: ts(i == tot.length - 1 ? 10 : 8, bold: true),
                          ),
                        ),
                        pw.Container(
                          width: 76,
                          alignment: pw.Alignment.centerRight,
                          child: pw.Text(
                            t.$2,
                            style: ts(
                              i == tot.length - 1 ? 11 : 9,
                              bold: i == tot.length - 1,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );

    final datos = pw.Table(
      border: pw.TableBorder.all(color: _negro, width: .7),
      columnWidths: {for (var i = 0; i < 4; i++) i: const pw.FlexColumnWidth()},
      children: [
        pw.TableRow(
          children: [
            for (final h in ['Código Cliente', 'Contacto', 'Moneda', 'Precios'])
              pw.Padding(
                padding: const pw.EdgeInsets.fromLTRB(5, 2, 5, 2),
                child: pw.Text(h, style: ts(9.5, bold: true)),
              ),
          ],
        ),
        pw.TableRow(
          children: [
            for (final v in [
              c.clienteId == null ? '—' : '${c.clienteId}',
              c.contacto.isEmpty ? '—' : c.contacto,
              '${c.moneda} · $ciudad',
              '${c.impuestoIncluidoEnPrecio ? 'Con' : 'Sin'} impuesto',
            ])
              pw.Padding(
                padding: const pw.EdgeInsets.fromLTRB(5, 3, 5, 3),
                child: pw.Text(v, style: ts(9)),
              ),
          ],
        ),
      ],
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.fromLTRB(_margen, _margen, _margen, 40),
        footer: (ctx) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            '${c.numero} · Página ${ctx.pageNumber} de ${ctx.pagesCount}',
            style: ts(8, color: const PdfColor.fromInt(0xFF444444)),
          ),
        ),
        build: (ctx) => [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      c.tienda,
                      style: ts(19, bold: true, italic: true, color: _azul),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(c.direccion, style: ts(9)),
                    pw.Text(
                      [
                        c.telefono,
                        c.correo,
                      ].where((x) => x.isNotEmpty).join(' · '),
                      style: ts(9),
                    ),
                  ],
                ),
              ),
              pw.Container(
                width: 175,
                decoration: pw.BoxDecoration(border: todo),
                child: pw.Table(
                  columnWidths: const {
                    0: pw.FixedColumnWidth(62),
                    1: pw.FlexColumnWidth(),
                  },
                  border: const pw.TableBorder(
                    horizontalInside: lado,
                    verticalInside: lado,
                  ),
                  children: [
                    pw.TableRow(
                      children: [
                        pw.Padding(
                          padding: const pw.EdgeInsets.fromLTRB(5, 2, 5, 2),
                          child: pw.Text(
                            'COTIZACIÓN',
                            style: ts(11, bold: true),
                          ),
                        ),
                        pw.SizedBox(),
                      ],
                    ),
                    for (final r in [
                      ('Número', c.numero, 9.0),
                      ('Emisión', fecha(c.fechaUtc), 8.0),
                      ('Vencimiento', fecha(c.venceUtc), 8.0),
                      ('Estado', c.estadoVisible, 9.0),
                    ])
                      pw.TableRow(
                        children: [
                          pw.Padding(
                            padding: const pw.EdgeInsets.fromLTRB(5, 2, 5, 2),
                            child: pw.Text(r.$1, style: ts(9)),
                          ),
                          pw.Padding(
                            padding: const pw.EdgeInsets.fromLTRB(5, 2, 5, 2),
                            child: pw.Align(
                              alignment: pw.Alignment.centerRight,
                              child: pw.Text(r.$2, style: ts(r.$3)),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 10, bottom: 12),
            child: pw.Center(
              child: pw.Text('COTIZACIÓN', style: ts(15, bold: true)),
            ),
          ),
          pw.Row(
            children: [
              pw.Expanded(child: caja('Presentado a:')),
              pw.SizedBox(width: 14),
              pw.Expanded(child: caja('Enviar a:')),
            ],
          ),
          pw.SizedBox(height: 10),
          datos,
          pw.Table(
            border: const pw.TableBorder(
              left: lado,
              right: lado,
              top: lado,
              verticalInside: lado,
            ),
            columnWidths: colAncho,
            children: filasDet,
          ),
          pie,
        ],
      ),
    );
    return doc.save();
  }
}
