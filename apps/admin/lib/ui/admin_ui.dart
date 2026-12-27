import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Tarjeta ERP (`.card`: borde #DDE3EB, radio 8, sombra 1).
class TarjetaErp extends StatelessWidget {
  const TarjetaErp({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.bordeIzq,
    this.onTap,
    this.fondo = Colors.white,
  });
  final Widget child;
  final EdgeInsets padding;
  final Color? bordeIzq;
  final VoidCallback? onTap;
  final Color fondo;

  @override
  Widget build(BuildContext context) {
    final contenido = Container(
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Tk.bordeSuave),
        boxShadow: Tk.sombra1,
      ),
      // El acento izquierdo (border-left de 4px) se dibuja aparte: Flutter no admite bordes
      // de colores distintos con esquinas redondeadas.
      child: ClipRRect(
        borderRadius: BorderRadius.circular(7),
        child: Stack(
          children: [
            Padding(padding: padding, child: child),
            if (bordeIzq != null)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: Container(width: 4, color: bordeIzq),
              ),
          ],
        ),
      ),
    );
    if (onTap == null) return contenido;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(onTap: onTap, child: contenido),
    );
  }
}

/// Encabezado de pantalla: título + descripción (`header.pt-0` de la web).
class EncabezadoPagina extends StatelessWidget {
  const EncabezadoPagina({super.key, required this.titulo, this.descripcion});
  final String titulo;
  final String? descripcion;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          titulo,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w600,
            color: Tk.texto,
          ),
        ),
        if (descripcion != null)
          Text(
            descripcion!,
            style: const TextStyle(fontSize: 14, color: Tk.textoSuave),
          ),
      ],
    ),
  );
}

/// Velo de carga sobre una sección (`app-loader`).
class VeloCarga extends StatelessWidget {
  const VeloCarga({super.key, required this.cargando, required this.child});
  final bool cargando;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      child,
      if (cargando)
        Positioned.fill(
          child: Container(
            color: Colors.white.withValues(alpha: .6),
            child: const Center(child: CircularProgressIndicator()),
          ),
        ),
    ],
  );
}
