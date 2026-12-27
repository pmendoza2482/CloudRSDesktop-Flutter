import 'package:flutter_riverpod/flutter_riverpod.dart';

enum NivelAviso { exito, advertencia, error, info }

class Aviso {
  Aviso(this.nivel, this.texto) : id = _seq++;
  static int _seq = 0;
  final int id;
  final NivelAviso nivel;
  final String texto;
}

/// Equivale al `ToastService` del POS web. La UI escucha y muestra el aviso.
class AvisoNotifier extends Notifier<Aviso?> {
  @override
  Aviso? build() => null;

  void exito(String t) => state = Aviso(NivelAviso.exito, t);
  void advertencia(String t) => state = Aviso(NivelAviso.advertencia, t);
  void error(String t) => state = Aviso(NivelAviso.error, t);
  void info(String t) => state = Aviso(NivelAviso.info, t);
}

final avisoProvider = NotifierProvider<AvisoNotifier, Aviso?>(
  AvisoNotifier.new,
);

/// Pide confirmación al usuario (diálogo). Lo implementa la UI.
typedef Confirmar = Future<bool> Function({
  required String titulo,
  required String mensaje,
  String confirmar,
  String cancelar,
  bool advertencia,
});
