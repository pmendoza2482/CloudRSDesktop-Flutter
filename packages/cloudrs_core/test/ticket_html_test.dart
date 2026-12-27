import 'dart:io';
import 'dart:ui' as ui;

import 'package:cloudrs_core/ui/ticket_html.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _ventaCss = '''
body{background:white;margin:0;padding:0}
.ticket{width:300px;font-family:'Consolas','Lucida Console',monospace;font-size:12px;padding:10px}
.center{text-align:center}
.info{width:100%;margin-top:5px;font-size:11px;border-collapse:collapse}
.info td{padding:1px 2px}
.items{width:100%;border-top:1px dashed black;border-bottom:1px dashed black;margin-top:6px;font-size:11px;border-collapse:collapse}
.items th{text-align:left;padding:2px}
.items td{padding:1px 2px}
.right{text-align:right}
.totales{width:100%;margin-top:5px;font-size:11px;border-collapse:collapse;table-layout:fixed}
.totales td{padding:1px 2px}
.totales td:first-child{width:60%;text-align:right}
.totales td:last-child{width:40%;text-align:right}
.total{font-weight:bold}
.item-descuento td{padding-top:0;padding-bottom:2px;font-size:10px}
.footer{margin-top:10px;text-align:center}
.small{font-size:10px}
@media print{.ticket{width:80mm;font-size:11px}body{margin:0}}
''';

const venta =
    '''<?xml version="1.0" encoding="utf-8"?>
<html><head><style>$_ventaCss</style></head><body><div class="ticket">
<div class="center">BITIACHESS<br>COLONIA SAN CARLOS DE SULA<br>BARRIO LAS PALMAS<br>SAN PEDRO SULA<br>25501245<br><br><b>FACTURA DE VENTA</b></div>
<table class="info"><tr><td>Cajero</td><td>Admin</td><td>POS</td><td>1</td></tr>
<tr><td>Fecha</td><td colspan="3">18/12/2026</td></tr><tr><td>Hora</td><td colspan="3">06:02 p. m.</td></tr>
<tr><td>Cliente</td><td colspan="3">MARCO TULIO MEDINA</td></tr></table><hr>
<table class="items"><tr><th style="width:40px">Cant</th><th>Descripcion/Cod</th><th style="width:80px" class="right">Valor</th></tr>
<tr><td>2X</td><td>BLOOMER P/SRA FIBRA<br><small>1077</small></td><td class="right">L. 37.00</td></tr>
<tr class="item-descuento"><td colspan="2">Descuento</td><td class="right">L. -5.00</td></tr>
<tr><td>3X</td><td>BOXER P/H MICRO P<br><small>1078</small></td><td class="right">L. 23.00</td></tr>
<tr><td>1X</td><td>BOXER P/H PIERNA LARGA<br><small>1093</small></td><td class="right">L. 40.00</td></tr></table><hr>
<table class="totales"><tr><td>Sub Total :</td><td class="right">L. 160.44</td></tr>
<tr><td>Rebajas y Descuentos :</td><td class="right">L. 10.00</td></tr>
<tr><td>I.S.V.15% :</td><td class="right">L. 22.56</td></tr><tr><td>I.S.V.18% :</td><td class="right">L. 0.00</td></tr>
<tr class="total"><td>Total :</td><td class="right">L. 173.00</td></tr></table><br>
<table class="totales"><tr><td>EFECTIVO :</td><td class="right">L. 200.00</td></tr><tr><td>Cambio :</td><td class="right">L. -27.00</td></tr></table>
<div class="footer">Bendecidos para Bendecir<br>La Factura es beneficio de todos<br>Exíjala<br><br>
<div class="small">Cantidad en letras<br><b>CIENTO SETENTA Y TRES LEMPIRAS EXACTOS</b><br><br>Referencia: 1164</div></div>
</div></body></html>''';

const _zCss = '''
.ticket{margin:0;padding:0;font-family:'Consolas';font-size:12px;width:280px;margin-left:auto;margin-right:auto;padding-top:8px;padding-bottom:8px;box-sizing:border-box}
.ticket .ticket-title{font-size:16px;font-weight:bold;border:1px solid black;padding:4px 0;margin:0 8px 6px 8px;text-align:center}
.ticket .ticket-tbl{width:calc(100% - 16px);margin:0 8px;border-collapse:collapse}
.ticket .ticket-tbl td{padding:2px 0;vertical-align:top}
.ticket .ticket-label{width:60%;text-align:left}
.ticket .ticket-value{width:40%;text-align:right}
.ticket .ticket-hr{border-top:1px dashed #000;margin:6px 0}
.ticket .ticket-bold{font-weight:bold}
.ticket .ticket-salidas-detalle{width:100%;table-layout:fixed;border-collapse:collapse}
.ticket .ticket-salidas-detalle td{padding:1px 0;vertical-align:top}
.ticket .ticket-salidas-comentario{width:60%;font-size:10px;line-height:1.25;white-space:pre-wrap;overflow-wrap:anywhere}
.ticket .ticket-salidas-monto{width:40%;text-align:right;white-space:nowrap}
''';

const z = '''<html><head><style>$_zCss</style></head><body><div class="ticket">
<div class="ticket-title">REPORTE Z</div><table class="ticket-tbl">
<tr><td class="ticket-label">Fecha Reporte</td><td class="ticket-value">18/12/2026</td></tr>
<tr><td colspan="2"><div class="ticket-hr"></div></td></tr>
<tr><td class="ticket-label">Gasto</td><td class="ticket-value">L. 50.00</td></tr>
<tr><td colspan="2"><table class="ticket-salidas-detalle"><tr><td class="ticket-salidas-comentario">- Compra de bolsas para despacho</td><td class="ticket-salidas-monto">L. 50.00</td></tr></table></td></tr>
<tr><td class="ticket-label">Total Cierre</td><td class="ticket-value">L. 1,250.00</td></tr>
<tr><td colspan="2"><div class="ticket-hr"></div></td></tr>
<tr><td colspan="2" class="ticket-bold">Imp Recolectado:</td></tr>
<tr><td class="ticket-label">ISV 15%</td><td class="ticket-value">L. 22.56</td></tr></table></div></body></html>''';

const cobro = '''<html><head><meta charset="utf-8"><style>
body{font-family:'Consolas',monospace;font-size:12px;margin:0;color:#000}
.ticket{width:72mm;padding:3mm;margin:auto} h2{text-align:center;font-size:16px}
table{width:100%;border-collapse:collapse} td,th{padding:3px;text-align:left}
.amount{text-align:right} .line{border-top:1px dashed #000;margin:8px 0}
@media print{.ticket{margin:0}}
</style></head><body><div class="ticket"><h2>BITIACHESS</h2><h2>RECIBO DE ABONO</h2>
<p>Recibo: 55<br>Fecha: 18/12/2026 06:02 p. m.<br>Cliente: MARCO TULIO MEDINA</p>
<div class="line"></div><table><tr><th>Venta</th><th class="amount">Abono</th><th class="amount">Pendiente</th></tr>
<tr><td>1164</td><td class="amount">100.00</td><td class="amount">73.00</td></tr></table><div class="line"></div>
<table><tr><td><strong>Total abonado</strong></td><td class="amount"><strong>100.00</strong></td></tr>
<tr><td>Cambio</td><td class="amount">0.00</td></tr></table><p>Importes en HNL. Conserve este comprobante.</p></div></body></html>''';

const devolucion = '''<html><head><style>
body{font:12px monospace;font-family:'Consolas',monospace;color:#000}.ticket{width:72mm;margin:auto}h2{text-align:center;font-size:15px}table{width:100%}td{padding:3px}.amount{text-align:right}
</style></head><body><div class="ticket"><h2>BITIACHESS</h2><p>Devolucion: 9 | Venta original: 1164</p><hr>
<table><tr><td>1 x BOXER P/H<br>Series: A1</td><td class="amount">40.00</td></tr></table><hr>
<table><tr><td>Total devolucion</td><td class="amount">40.00</td></tr></table></div></body></html>''';

Future<void> _png(WidgetTester t, String html, String nombre) async {
  final clave = GlobalKey();
  await t.pumpWidget(
    MaterialApp(
      home: Scaffold(
        backgroundColor: Colors.grey,
        body: SingleChildScrollView(
          child: Center(
            child: RepaintBoundary(
              key: clave,
              child: ColoredBox(color: Colors.white, child: TicketHtml(html)),
            ),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  await t.runAsync(() async {
    final o =
        clave.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await o.toImage(pixelRatio: 2);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    final dir = Platform.environment['TICKET_OUT'];
    if (dir != null) {
      File('$dir/$nombre.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    }
  });
}

void main() {
  for (final (n, h) in [('cobro', cobro), ('devolucion', devolucion)]) {
    testWidgets('$n: renderiza sin errores', (t) async {
      t.view.physicalSize = const Size(800, 1000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await _png(t, h, n);
      expect(
        find.textContaining('BITIACHESS', findRichText: true),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    });
  }

  setUpAll(() async {
    final f = File('C:/Windows/Fonts/consola.ttf');
    if (f.existsSync()) {
      final l = FontLoader('Consolas')
        ..addFont(Future.value(ByteData.view(f.readAsBytesSync().buffer)));
      await l.load();
    }
  });

  test('limpia la declaración xml', () {
    expect(
      limpiarTicketHtml('<?xml version="1.0"?>\n<div>x</div>'),
      '<div>x</div>',
    );
  });

  testWidgets(
    'venta: tablas, colspan, totales alineados y <style> no visible',
    (t) async {
      t.view.physicalSize = const Size(800, 1400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await _png(t, venta, 'venta');
      expect(find.textContaining('.ticket{', findRichText: true), findsNothing);
      expect(
        find.textContaining('FACTURA DE VENTA', findRichText: true),
        findsOneWidget,
      );
      final total = t.getTopRight(
        find.textContaining('L. 173.00', findRichText: true),
      );
      final cant = t.getTopRight(
        find.textContaining('L. 37.00', findRichText: true),
      );
      expect(
        (total.dx - cant.dx).abs() < 14,
        isTrue,
        reason: 'valores alineados a la derecha: ${total.dx} vs ${cant.dx}',
      );
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Z: calc(), tabla anidada y separadores', (t) async {
    t.view.physicalSize = const Size(800, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await _png(t, z, 'z');
    expect(
      find.textContaining('REPORTE Z', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining('Compra de bolsas', findRichText: true),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);
  });
}
