import 'package:flutter/material.dart';
import 'package:cloudrs_core/theme/app_theme.dart';

/// Alerta "Venta pendiente de confirmación" del panel derecho (idempotencia).
class AlertaVentaPendiente extends StatelessWidget {
  const AlertaVentaPendiente({
    super.key,
    required this.solicitudId,
    required this.mensaje,
    required this.ocupado,
    required this.onConsultar,
    required this.onReintentar,
    this.titulo = 'Venta',
    this.reintentar = 'Reintentar misma venta',
  });

  final String titulo, reintentar;

  final String solicitudId, mensaje;
  final bool ocupado;
  final VoidCallback onConsultar, onReintentar;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFDF3DC),
        border: Border.all(color: const Color(0xFFEBD08A)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$titulo pendiente de confirmación: $solicitudId',
              style: const TextStyle(fontSize: 13.6, color: Color(0xFF6B4800))),
          if (mensaje.isNotEmpty)
            Text(mensaje, style: const TextStyle(fontSize: 13.6, color: Color(0xFF6B4800))),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 6, children: [
            OutlinedButton(
              onPressed: ocupado ? null : onConsultar,
              style: OutlinedButton.styleFrom(foregroundColor: Tk.primario, visualDensity: VisualDensity.compact),
              child: const Text('Consultar resultado'),
            ),
            OutlinedButton(
              onPressed: ocupado ? null : onReintentar,
              style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF667286), visualDensity: VisualDensity.compact),
              child: Text(reintentar),
            ),
          ]),
        ],
      ),
    );
  }
}
