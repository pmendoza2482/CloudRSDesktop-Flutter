import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/configuracion_repository.dart';
import '../../data/personas_repository.dart';
import 'catalogo_ui.dart';

const maxTextoPersonalizado = 35;

/// Etiquetas personalizadas (`TEXTOPERSONALIZADO1_LABEL`…) del tipo 'C' (cliente) o 'P' (proveedor).
final etiquetasPersonalizadasProvider = FutureProvider.autoDispose
    .family<Map<String, String>, String>((ref, tipo) async {
      try {
        final l = await ref
            .read(configuracionRepositoryProvider)
            .etiquetas(tipo);
        return {
          for (final e in l)
            if (e.clave.isNotEmpty && e.valor.isNotEmpty) e.clave: e.valor,
        };
      } catch (_) {
        return const {}; // las etiquetas son opcionales: se usan los nombres por defecto
      }
    });

/// Controladores de los 15 campos personalizados de una persona.
class PersonalizadosCtl {
  final texto = List.generate(5, (_) => TextEditingController());
  final numero = List.generate(5, (_) => TextEditingController());
  final fecha = List.generate(5, (_) => TextEditingController());

  void cargar(Map<String, dynamic> d) {
    for (var i = 0; i < 5; i++) {
      texto[i].text = (d[clavesTexto[i]] ?? '').toString();
      final n = d[clavesNumero[i]];
      numero[i].text = n == null
          ? ''
          : (n is num && n == n.truncate() ? '${n.toInt()}' : '$n');
      // Se conserva la fecha del backend sin conversión de zona: solo yyyy-MM-dd.
      final f = (d[clavesFecha[i]] ?? '').toString().trim();
      fecha[i].text = f.length >= 10 ? f.substring(0, 10) : f;
    }
  }

  /// Campos normalizados como la web: vacío → null, texto recortado a 35.
  Map<String, dynamic> toJson() => {
    for (var i = 0; i < 5; i++) ...{
      clavesTexto[i]: texto[i].text.isEmpty
          ? null
          : (texto[i].text.length > maxTextoPersonalizado
                ? texto[i].text.substring(0, maxTextoPersonalizado)
                : texto[i].text),
      clavesNumero[i]: double.tryParse(numero[i].text.trim()),
      clavesFecha[i]: fecha[i].text.trim().isEmpty
          ? null
          : fecha[i].text.trim(),
    },
  };

  void dispose() {
    for (final c in [...texto, ...numero, ...fecha]) {
      c.dispose();
    }
  }
}

/// Pestaña "Adicional" (campos personalizados) de clientes y proveedores.
class PersonalizadosTab extends StatelessWidget {
  const PersonalizadosTab({
    super.key,
    required this.ctl,
    required this.etiquetas,
  });
  final PersonalizadosCtl ctl;
  final Map<String, String> etiquetas;

  String _l(String clave, String def) => etiquetas[clave] ?? def;

  Widget _grupo(List<Widget> campos) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [for (final c in campos) SizedBox(width: 240, child: c)],
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _grupo([
        for (var i = 0; i < 5; i++)
          CampoTexto(
            etiqueta: _l(
              'TEXTOPERSONALIZADO${i + 1}_LABEL',
              'Texto personalizado ${i + 1}',
            ),
            controller: ctl.texto[i],
            maxLength: maxTextoPersonalizado,
          ),
      ]),
      _grupo([
        for (var i = 0; i < 5; i++)
          CampoTexto(
            etiqueta: _l(
              'NUMEROPERSONALIZADO${i + 1}_LABEL',
              'Número personalizado ${i + 1}',
            ),
            controller: ctl.numero[i],
            numerico: true,
            decimal: true,
          ),
      ]),
      _grupo([
        for (var i = 0; i < 5; i++)
          CampoFecha(
            etiqueta: _l(
              'FECHAPERSONALIZADA${i + 1}_LABEL',
              'Fecha personalizada ${i + 1}',
            ),
            controller: ctl.fecha[i],
          ),
      ]),
    ],
  );
}

/// Casilla con etiqueta a la derecha (`form-check`).
class CasillaForm extends StatelessWidget {
  const CasillaForm(
    this.texto, {
    super.key,
    required this.valor,
    required this.onCambio,
  });
  final String texto;
  final bool valor;
  final ValueChanged<bool>? onCambio;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onCambio == null ? null : () => onCambio!(!valor),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Checkbox(
          value: valor,
          onChanged: onCambio == null ? null : (v) => onCambio!(v ?? false),
        ),
        Flexible(
          child: Text(
            texto,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Tk.texto),
          ),
        ),
      ],
    ),
  );
}
