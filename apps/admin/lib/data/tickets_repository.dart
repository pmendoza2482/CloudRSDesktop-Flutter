import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_base.dart';

/// Comprobantes del Diario (`/Diario/diario/{id}` y `/Diario/transaccion/{id}`).
class TicketsRepository extends ApiBase {
  TicketsRepository(super.dio);

  Future<String> _html(String ruta, String noHay) => llamar(() async {
    final r = await dio.get<dynamic>(ruta);
    final m = mapa(r.data, noHay);
    final d = m['data'];
    var html = d is Map ? '${d['ticketHtml'] ?? ''}' : '';
    // Igual que la web: se quita la declaración `<?xml ...?>` inicial.
    html = html
        .replaceFirst(
          RegExp(r'^\s*<\?xml[^>]*\?>\s*', caseSensitive: false),
          '',
        )
        .trim();
    if (html.isEmpty) throw ApiException(noHay);
    return html;
  }, noHay);

  Future<String> porDiario(int diarioId) => _html(
    '/Diario/diario/$diarioId',
    'No fue posible obtener el comprobante.',
  );

  Future<String> porTransaccion(int transaccionId) => _html(
    '/Diario/transaccion/$transaccionId',
    'No se encontró un ticket para esta transacción.',
  );
}

final ticketsRepositoryProvider = Provider<TicketsRepository>(
  (ref) => TicketsRepository(ref.watch(dioProvider)),
);
