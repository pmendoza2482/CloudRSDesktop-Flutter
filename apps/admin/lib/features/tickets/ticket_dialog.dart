import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/dialogo.dart';
import 'package:cloudrs_core/ui/ticket_html.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/tickets_repository.dart';
import '../../ui/catalogo/catalogo_ui.dart';

/// Visor de solo lectura del ticket/comprobante de una transacción o de un diario.
class TicketDialog extends ConsumerStatefulWidget {
  const TicketDialog.transaccion(int id, {super.key, this.aviso = ''})
    : transaccionId = id,
      diarioId = null;
  const TicketDialog.diario(int id, {super.key, this.aviso = ''})
    : diarioId = id,
      transaccionId = null;

  final int? transaccionId, diarioId;
  final String aviso;

  static Future<void> mostrarTransaccion(BuildContext c, int id) =>
      showDialog<void>(
        context: c,
        barrierDismissible: false,
        builder: (_) => TicketDialog.transaccion(id),
      );

  static Future<void> mostrarDiario(BuildContext c, int id) => showDialog<void>(
    context: c,
    barrierDismissible: false,
    builder: (_) => TicketDialog.diario(id),
  );

  @override
  ConsumerState<TicketDialog> createState() => _TicketDialogState();
}

class _TicketDialogState extends ConsumerState<TicketDialog> {
  String? _html;
  String _error = '';
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = '';
    });
    final repo = ref.read(ticketsRepositoryProvider);
    try {
      final h = widget.transaccionId != null
          ? await repo.porTransaccion(widget.transaccionId!)
          : await repo.porDiario(widget.diarioId!);
      if (mounted) setState(() => _html = h);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final titulo = widget.transaccionId != null
        ? 'Factura · Transacción ${widget.transaccionId}'
        : 'Comprobante · Diario ${widget.diarioId}';
    return AppDialog(
      titulo: titulo,
      ancho: 460,
      onCerrar: () => Navigator.of(context).pop(),
      footer: Align(
        alignment: Alignment.centerRight,
        child: BtnSecundario(
          'Cerrar',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 520),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.aviso.isNotEmpty)
                AlertaCat(widget.aviso, tipo: 'advertencia'),
              if (_cargando)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(
                    child: Text(
                      'Cargando...',
                      style: TextStyle(color: Tk.textoSuave),
                    ),
                  ),
                ),
              if (!_cargando && _error.isNotEmpty)
                AlertaCat(_error, tipo: 'advertencia', accion: _cargar),
              if (!_cargando && _html != null)
                Center(
                  child: Container(
                    width: 400,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: Tk.bordeSuave),
                    ),
                    child: TicketHtml(_html!),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
