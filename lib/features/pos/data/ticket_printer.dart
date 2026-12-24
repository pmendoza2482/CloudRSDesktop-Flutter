import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/ui/navigator_key.dart';

/// Impresión silenciosa del recibo (reemplaza al agente de impresión de la versión web).
///
/// [impresora] null = impresora predeterminada de Windows.
abstract interface class TicketPrinter {
  Future<void> imprimir({
    required String? impresora,
    required String ticketHtml,
  });

  /// PDF del ticket (rollo de 80 mm) para exportar.
  Future<Uint8List> aPdf(String ticketHtml);
}

/// Ancho lógico (px) con el que se compone el ticket; se escala al rollo de 80 mm.
const double _anchoTicketPx = 380;

/// Ancho del rollo 80 mm en puntos PDF (igual que el export web).
const double _anchoRolloPt = 226.77;

/// El ticket llega del backend como HTML: se compone con el motor de Flutter, se rasteriza
/// y se envía como PDF de rollo al driver de la impresora (sirve para térmicas y de oficina).
class TicketPrinterWindows implements TicketPrinter {
  @override
  Future<Uint8List> aPdf(String ticketHtml) async {
    final png = await _rasterizar(ticketHtml);
    final img = pw.MemoryImage(png.bytes);
    final ancho = _anchoRolloPt - 20;
    final alto = ancho * png.alto / png.ancho;
    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(_anchoRolloPt, alto + 24),
        margin: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        build: (_) => pw.Image(img, width: ancho, height: alto),
      ),
    );
    return doc.save();
  }

  @override
  Future<void> imprimir({
    required String? impresora,
    required String ticketHtml,
  }) async {
    final pdf = await aPdf(ticketHtml);
    final lista = await Printing.listPrinters();
    if (lista.isEmpty) {
      throw UnsupportedError('No hay impresoras instaladas en este equipo.');
    }
    Printer? destino;
    if (impresora == null || impresora.trim().isEmpty) {
      destino = lista.where((x) => x.isDefault).firstOrNull ?? lista.first;
    } else {
      final buscado = impresora.trim().toLowerCase();
      destino = lista.where((x) => x.name.toLowerCase() == buscado).firstOrNull;
      if (destino == null) {
        throw UnsupportedError(
          'No se encontró la impresora "$impresora" en este equipo.',
        );
      }
    }
    final ok = await Printing.directPrintPdf(
      printer: destino,
      onLayout: (_) async => pdf,
      name: 'Recibo',
    );
    if (!ok) {
      throw UnsupportedError(
        'Windows rechazó el trabajo de impresión en "${destino.name}".',
      );
    }
  }

  Future<({Uint8List bytes, int ancho, int alto})> _rasterizar(
    String html,
  ) async {
    final overlay = navigatorKey.currentState?.overlay;
    if (overlay == null) {
      throw UnsupportedError('La aplicación no está lista para imprimir.');
    }
    final clave = GlobalKey();
    final entrada = OverlayEntry(
      builder: (_) => Positioned(
        left: -10000,
        top: 0,
        width: _anchoTicketPx,
        child: Material(
          color: Colors.white,
          child: RepaintBoundary(
            key: clave,
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.all(8),
              child: DefaultTextStyle(
                style: const TextStyle(
                  fontFamily: 'Consolas',
                  fontSize: 13,
                  color: Colors.black,
                  height: 1.25,
                ),
                child: HtmlWidget(html),
              ),
            ),
          ),
        ),
      ),
    );
    overlay.insert(entrada);
    try {
      await WidgetsBinding.instance.endOfFrame;
      await Future<void>.delayed(const Duration(milliseconds: 150));
      await WidgetsBinding.instance.endOfFrame;
      final obj =
          clave.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (obj == null) {
        throw UnsupportedError('No fue posible componer el recibo.');
      }
      final imagen = await obj.toImage(pixelRatio: 3);
      final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
      if (datos == null) {
        throw UnsupportedError('No fue posible componer el recibo.');
      }
      return (
        bytes: datos.buffer.asUint8List(),
        ancho: imagen.width,
        alto: imagen.height,
      );
    } finally {
      entrada.remove();
      entrada.dispose();
    }
  }
}

/// Guarda un PDF en la carpeta Descargas y lo abre con el visor predeterminado.
Future<String> guardarYAbrirPdf(String nombre, Uint8List bytes) async {
  final home = Platform.environment['USERPROFILE'] ?? Directory.systemTemp.path;
  final dir = Directory(p.join(home, 'Downloads'));
  if (!dir.existsSync()) dir.createSync(recursive: true);
  final archivo = File(p.join(dir.path, nombre));
  await archivo.writeAsBytes(bytes, flush: true);
  await launchUrl(Uri.file(archivo.path));
  return archivo.path;
}
