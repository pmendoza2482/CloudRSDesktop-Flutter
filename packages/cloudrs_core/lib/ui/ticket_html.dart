import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as parser;

import 'ticket_css.dart';
import 'ticket_tabla.dart';

/// Quita la declaración `<?xml ...?>` que antepone el backend.
String limpiarTicketHtml(String html) => html
    .replaceFirst(RegExp(r'^\s*<\?xml[^>]*\?>\s*', caseSensitive: false), '')
    .trim();

/// Cómo se presenta el ticket.
/// - [pantalla]: igual que el visor web (reglas base de Bootstrap: interlineado 1.5, `hr` suave).
/// - [impresion]: valores por defecto de un navegador (interlineado normal, márgenes compactos).
enum ModoTicket { pantalla, impresion }

const _uaPantalla = '''
body{margin:0}
p{margin:0 0 16px}
h2{margin:0 0 8px;font-size:24px;font-weight:bold;line-height:1.2}
hr{margin:16px 0;border-top:1px solid rgba(0,0,0,.25)}
b,strong,th{font-weight:bold}
small{font-size:.875em}
table{border-collapse:collapse}
''';

const _uaImpresion = '''
body{margin:8px}
p{margin:12px 0}
h2{margin:.83em 0;font-size:1.5em;font-weight:bold}
hr{margin:6px 0;border-top:1px solid #9a9a9a;border-bottom:1px solid #eeeeee}
b,strong,th{font-weight:bold}
th{text-align:center}
small{font-size:.8333em}
td,th{padding:1px}
table{border-spacing:2px}
''';

// ----------------------------------------------------------------- estilo

class _B {
  const _B(this.w, this.estilo, this.color);
  static const ninguno = _B(0, 'none', Colors.transparent);
  final double w;
  final String estilo;
  final Color color;
}

const _tagsBloque = {
  'html',
  'body',
  'div',
  'p',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'table',
  'hr',
  'ul',
  'ol',
  'li',
  'section',
  'center',
  'pre',
};

class _Est {
  const _Est({
    required this.fs,
    required this.bold,
    required this.color,
    required this.align,
    required this.lh,
    required this.lhNormal,
    required this.pre,
    required this.nowrap,
    required this.colapsa,
    required this.espacio,
    this.width = const Dim.auto(),
    this.alto,
    this.mt = 0,
    this.mr = 0,
    this.mb = 0,
    this.ml = 0,
    this.autoL = false,
    this.autoR = false,
    this.pt = 0,
    this.pr = 0,
    this.pb = 0,
    this.pl = 0,
    this.bt = _B.ninguno,
    this.br = _B.ninguno,
    this.bb = _B.ninguno,
    this.bl = _B.ninguno,
    this.bg,
    this.borderBox = false,
    this.fija = false,
    this.display = 'inline',
  });

  // heredados
  final double fs, lh, lhNormal, espacio;
  final bool bold, pre, nowrap, colapsa;
  final Color color;
  final TextAlign align;

  // de la caja (no heredados)
  final Dim width;
  final double? alto;
  final double mt, mr, mb, ml, pt, pr, pb, pl;
  final bool autoL, autoR, borderBox, fija;
  final _B bt, br, bb, bl;
  final Color? bg;
  final String display;

  factory _Est.raiz(double lh) => _Est(
    fs: 16,
    bold: false,
    color: Colors.black,
    align: TextAlign.left,
    lh: lh,
    lhNormal: lh,
    pre: false,
    nowrap: false,
    colapsa: false,
    espacio: 2,
  );

  _Est derivar(Map<String, String> d, String tag) {
    var fs = this.fs;
    final f = d['font-size'];
    if (f != null) fs = longitud(f, this.fs, baseEm: this.fs) ?? this.fs;

    var bold = this.bold;
    final fw = d['font-weight'];
    if (fw != null) {
      bold = fw == 'bold' || fw == 'bolder' || (int.tryParse(fw) ?? 0) >= 600;
    }
    final color = d['color'] == null
        ? this.color
        : parseColor(d['color']!, this.color) ?? this.color;
    var align = this.align;
    switch (d['text-align']) {
      case 'right' || 'end':
        align = TextAlign.right;
      case 'center':
        align = TextAlign.center;
      case 'left' || 'start' || 'justify':
        align = TextAlign.left;
    }
    var lh = this.lh;
    final l = d['line-height'];
    if (l != null) {
      if (l == 'normal') {
        lh = lhNormal;
      } else {
        final n = double.tryParse(l);
        if (n != null) {
          lh = n;
        } else {
          final px = longitud(l, fs);
          if (px != null && fs > 0) lh = px / fs;
        }
      }
    }
    var pre = this.pre, nowrap = this.nowrap;
    final ws = d['white-space'];
    if (ws != null) {
      pre = ws.startsWith('pre');
      nowrap = ws == 'nowrap';
    }
    final colapsa = d['border-collapse'] == null
        ? this.colapsa
        : d['border-collapse'] == 'collapse';
    final espacio = d['border-spacing'] == null
        ? this.espacio
        : longitud(d['border-spacing']!.split(' ').first, fs) ?? this.espacio;

    double lado(String k) {
      final v = d[k];
      return v == null ? 0 : longitud(v, fs) ?? 0;
    }

    _B borde(String l) {
      final estilo = d['border-$l-style'] ?? 'none';
      if (estilo == 'none' || estilo == 'hidden') return _B.ninguno;
      final w = d['border-$l-width'] ?? 'medium';
      final ancho = switch (w) {
        'thin' => 1.0,
        'medium' => 3.0,
        'thick' => 5.0,
        _ => longitud(w, fs) ?? 0,
      };
      final c = parseColor(d['border-$l-color'] ?? 'currentcolor', color);
      return _B(ancho, estilo, c ?? color);
    }

    final alto = d['height'] == null ? null : longitud(d['height']!, fs);
    return _Est(
      fs: fs,
      bold: bold,
      color: color,
      align: align,
      lh: lh,
      lhNormal: lhNormal,
      pre: pre,
      nowrap: nowrap,
      colapsa: colapsa,
      espacio: espacio,
      width: d['width'] == null ? const Dim.auto() : parseDim(d['width']!, fs),
      alto: alto,
      mt: lado('margin-top'),
      mr: lado('margin-right'),
      mb: lado('margin-bottom'),
      ml: lado('margin-left'),
      autoL: d['margin-left'] == 'auto',
      autoR: d['margin-right'] == 'auto',
      pt: lado('padding-top'),
      pr: lado('padding-right'),
      pb: lado('padding-bottom'),
      pl: lado('padding-left'),
      bt: borde('top'),
      br: borde('right'),
      bb: borde('bottom'),
      bl: borde('left'),
      bg: d['background-color'] == null
          ? null
          : parseColor(d['background-color']!, color),
      borderBox: d['box-sizing'] == 'border-box',
      fija: d['table-layout'] == 'fixed',
      display: d['display'] ?? (_tagsBloque.contains(tag) ? 'block' : 'inline'),
    );
  }

  double get hExtra => pl + pr + bl.w + br.w;
  double get vExtra => pt + pb + bt.w + bb.w;
  EdgeInsets get relleno =>
      EdgeInsets.fromLTRB(pl + bl.w, pt + bt.w, pr + br.w, pb + bb.w);
  bool get hayBorde => bt.w > 0 || br.w > 0 || bb.w > 0 || bl.w > 0;

  TextStyle get texto => TextStyle(
    fontFamily: 'Consolas',
    fontFamilyFallback: const [
      'Lucida Console',
      'Cascadia Mono',
      'Courier New',
      'monospace',
    ],
    fontSize: fs,
    fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
    color: color,
    height: lh,
    letterSpacing: 0,
  );
}

// ---------------------------------------------------------------- pintor

class _BordesPintor extends CustomPainter {
  _BordesPintor(this.e);
  final _Est e;

  void _linea(Canvas c, _B b, Offset a, Offset z) {
    if (b.w <= 0) return;
    final p = Paint()
      ..color = b.color
      ..strokeWidth = b.w
      ..style = PaintingStyle.stroke;
    if (b.estilo != 'dashed' && b.estilo != 'dotted') {
      c.drawLine(a, z, p);
      return;
    }
    final largo = (z - a).distance;
    final dir = (z - a) / largo;
    final seg = b.estilo == 'dotted' ? b.w : b.w * 3;
    var t = 0.0;
    while (t < largo) {
      c.drawLine(a + dir * t, a + dir * math.min(t + seg, largo), p);
      t += seg * 2;
    }
  }

  @override
  void paint(Canvas canvas, Size s) {
    _linea(canvas, e.bt, Offset(0, e.bt.w / 2), Offset(s.width, e.bt.w / 2));
    _linea(
      canvas,
      e.bb,
      Offset(0, s.height - e.bb.w / 2),
      Offset(s.width, s.height - e.bb.w / 2),
    );
    _linea(canvas, e.bl, Offset(e.bl.w / 2, 0), Offset(e.bl.w / 2, s.height));
    _linea(
      canvas,
      e.br,
      Offset(s.width - e.br.w / 2, 0),
      Offset(s.width - e.br.w / 2, s.height),
    );
  }

  @override
  bool shouldRepaint(_BordesPintor o) => false;
}

// ------------------------------------------------------------ constructor

class _Seg {
  _Seg(this.t, this.st);
  String t;
  final TextStyle st;
}

class _Ws {
  bool inicio = true, espacio = false;
  void reset() {
    inicio = true;
    espacio = false;
  }
}

class _Item {
  _Item(this.w, this.mt, this.mb);
  final Widget w;
  final double mt, mb;
}

class _Constructor {
  _Constructor(this.hoja);
  final HojaCss hoja;

  static const _omitir = {'style', 'script', 'head', 'title', 'meta', 'link'};

  _Est _est(dom.Element e, _Est p) =>
      p.derivar(hoja.para(e), e.localName ?? '');

  // ------------------------------------------------------------ inline

  void _texto(String texto, _Est e, List<_Seg> run, _Ws ws) {
    var s = e.pre ? texto : texto.replaceAll(RegExp(r'\s+'), ' ');
    if (!e.pre && s.startsWith(' ') && (ws.inicio || ws.espacio)) {
      s = s.substring(1);
    }
    if (s.isEmpty) return;
    run.add(_Seg(s, e.texto));
    ws.inicio = false;
    ws.espacio = s.endsWith(' ');
  }

  void _salto(_Est e, List<_Seg> run, _Ws ws) {
    if (ws.espacio && run.isNotEmpty && run.last.t.endsWith(' ')) {
      run.last.t = run.last.t.substring(0, run.last.t.length - 1);
    }
    run.add(_Seg('\n', e.texto));
    ws
      ..inicio = true
      ..espacio = false;
  }

  void _inline(dom.Element n, _Est e, List<_Seg> run, _Ws ws) {
    for (final h in n.nodes) {
      if (h is dom.Text) {
        _texto(h.text, e, run, ws);
      } else if (h is dom.Element && !_omitir.contains(h.localName)) {
        if (h.localName == 'br') {
          _salto(e, run, ws);
        } else {
          final he = _est(h, e);
          if (he.display != 'none') _inline(h, he, run, ws);
        }
      }
    }
  }

  Widget? _runWidget(List<_Seg> run, _Est e) {
    if (run.isEmpty) return null;
    final ultimo = run.last;
    if (!e.pre && ultimo.t.endsWith(' ')) {
      ultimo.t = ultimo.t.substring(0, ultimo.t.length - 1);
    }
    if (run.every((s) => s.t.trim().isEmpty && !s.t.contains('\n'))) {
      return null;
    }
    return Text.rich(
      TextSpan(
        children: [for (final s in run) TextSpan(text: s.t, style: s.st)],
      ),
      textAlign: e.align,
      softWrap: !e.nowrap,
      style: e.texto,
    );
  }

  // ------------------------------------------------------------- bloque

  List<_Item> contenido(dom.Node padre, _Est ep) {
    final items = <_Item>[];
    var run = <_Seg>[];
    final ws = _Ws();
    void vaciar() {
      final w = _runWidget(run, ep);
      if (w != null) items.add(_Item(w, 0, 0));
      run = <_Seg>[];
      ws.reset();
    }

    for (final n in padre.nodes) {
      if (n is dom.Text) {
        _texto(n.text, ep, run, ws);
      } else if (n is dom.Element && !_omitir.contains(n.localName)) {
        if (n.localName == 'br') {
          _salto(ep, run, ws);
          continue;
        }
        final e = _est(n, ep);
        if (e.display == 'none') continue;
        if (e.display == 'inline') {
          _inline(n, e, run, ws);
        } else {
          vaciar();
          items.add(n.localName == 'table' ? _tabla(n, e) : _bloque(n, e));
        }
      }
    }
    vaciar();
    return items;
  }

  Widget columna(List<_Item> items) {
    if (items.isEmpty) return const SizedBox.shrink();
    final hijos = <Widget>[];
    for (var i = 0; i < items.length; i++) {
      if (i > 0) {
        final gap = math.max(items[i - 1].mb, items[i].mt);
        if (gap > 0) hijos.add(SizedBox(height: gap));
      }
      hijos.add(items[i].w);
    }
    return Padding(
      padding: EdgeInsets.only(top: items.first.mt, bottom: items.last.mb),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: hijos,
      ),
    );
  }

  Widget _decorada(Widget hijo, _Est e) {
    Widget w = hijo;
    if (e.alto != null) {
      w = SizedBox(height: e.alto, child: w);
    }
    if (e.hayBorde || e.bg != null || e.vExtra > 0 || e.hExtra > 0) {
      w = Container(
        color: e.bg,
        padding: e.relleno,
        foregroundDecoration: null,
        child: w,
      );
      if (e.hayBorde) {
        w = CustomPaint(foregroundPainter: _BordesPintor(e), child: w);
      }
    }
    return w;
  }

  _Item _bloque(dom.Element n, _Est e) {
    final dentro = n.localName == 'hr'
        ? const SizedBox.shrink()
        : columna(contenido(n, e));
    final caja = _decorada(dentro, e);
    return _Item(_ancho(caja, e), e.mt, e.mb);
  }

  /// Aplica ancho y márgenes horizontales a una caja (resuelve % contra el contenedor).
  Widget _ancho(Widget caja, _Est e) => AnchoCss(
    ancho: e.width,
    extra: e.borderBox ? 0 : e.hExtra,
    ml: e.ml,
    mr: e.mr,
    centrado: e.autoL && e.autoR,
    encoger: false,
    child: caja,
  );

  // -------------------------------------------------------------- tabla

  void _filas(dom.Element t, _Est et, List<(dom.Element, _Est)> out) {
    for (final h in t.children) {
      final tag = h.localName;
      if (tag == 'tr') {
        out.add((h, _est(h, et)));
      } else if (tag == 'thead' || tag == 'tbody' || tag == 'tfoot') {
        _filas(h, _est(h, et), out);
      }
    }
  }

  _Item _tabla(dom.Element n, _Est e) {
    final filas = <(dom.Element, _Est)>[];
    _filas(n, e, filas);
    final celdas = <Widget>[];
    for (var f = 0; f < filas.length; f++) {
      var col = 0;
      final (tr, etr) = filas[f];
      for (final td in tr.children) {
        if (td.localName != 'td' && td.localName != 'th') continue;
        final ec = _est(td, etr);
        final span = math.max(
          1,
          int.tryParse(td.attributes['colspan'] ?? '') ?? 1,
        );
        var ancho = ec.width;
        if (ancho.px != null && !ec.borderBox) {
          ancho = Dim.px(ancho.px! + ec.hExtra);
        }
        final interior = _decorada(columna(contenido(td, ec)), ec);
        celdas.add(
          CeldaTabla(
            fila: f,
            col: col,
            span: span,
            ancho: ancho,
            child: interior,
          ),
        );
        col += span;
      }
    }
    final espacio = e.colapsa ? 0.0 : e.espacio;
    final auto = e.width.esAuto;
    final tabla = _decorada(
      TablaCss(
        ancho: auto ? const Dim.auto() : const Dim.pct(100),
        fija: e.fija,
        espacio: espacio,
        children: celdas,
      ),
      e,
    );
    final caja = AnchoCss(
      ancho: e.width,
      extra: 0,
      ml: e.ml,
      mr: e.mr,
      centrado: e.autoL && e.autoR,
      encoger: auto,
      child: tabla,
    );
    return _Item(caja, e.mt, e.mb);
  }
}

// ----------------------------------------------------------------- widget

/// Ticket/comprobante HTML del backend (plantillas XSLT: tablas, `<style>` embebido, `colspan`,
/// tablas anidadas, `:first-child`/`:last-child`, `calc()`, especificidad). No usa un WebView.
class TicketHtml extends StatelessWidget {
  const TicketHtml(
    this.html, {
    super.key,
    this.ancho = 340,
    this.modo = ModoTicket.pantalla,
  });
  final String html;

  /// Ancho del lienzo en px lógicos (el ticket de venta mide 320 px).
  final double ancho;
  final ModoTicket modo;

  @override
  Widget build(BuildContext context) {
    final doc = parser.parse(limpiarTicketHtml(html));
    final hoja = HojaCss()
      ..agregar(modo == ModoTicket.pantalla ? _uaPantalla : _uaImpresion);
    for (final s in doc.querySelectorAll('style')) {
      hoja.agregar(s.text, base: 1000);
    }
    final body = doc.body;
    if (body == null) return const SizedBox.shrink();
    final c = _Constructor(hoja);
    final raiz = _Est.raiz(modo == ModoTicket.pantalla ? 1.5 : 1.17);
    final eb = raiz.derivar(hoja.para(body), 'body');
    return SizedBox(
      width: ancho,
      child: DefaultTextStyle(
        style: eb.texto,
        child: Padding(
          padding: EdgeInsets.fromLTRB(eb.ml, eb.mt, eb.mr, eb.mb),
          child: c.columna(c.contenido(body, eb)),
        ),
      ),
    );
  }
}
