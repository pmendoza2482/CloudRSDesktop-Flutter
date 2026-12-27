import 'dart:async';

import 'package:uuid/uuid.dart';

import 'package:cloudrs_core/network/api_exception.dart';
import '../data/pending_sale_store.dart';
import '../data/pos_repository.dart';

/// Estado visible de una operación idempotente (cobro/devolución) en curso.
class SolicitudEstado {
  const SolicitudEstado({
    this.pendiente,
    this.mensaje = '',
    this.bloqueada = false,
    this.consultando = false,
    this.guardando = false,
  });
  final VentaPendiente? pendiente;
  final String mensaje;

  /// `*_SOLICITUD_REUTILIZADA`: requiere revisión manual, no se reintenta.
  final bool bloqueada;
  final bool consultando, guardando;

  SolicitudEstado copyWith({
    Object? pendiente = _sin,
    String? mensaje,
    bool? bloqueada,
    bool? consultando,
    bool? guardando,
  }) =>
      SolicitudEstado(
        pendiente: identical(pendiente, _sin) ? this.pendiente : pendiente as VentaPendiente?,
        mensaje: mensaje ?? this.mensaje,
        bloqueada: bloqueada ?? this.bloqueada,
        consultando: consultando ?? this.consultando,
        guardando: guardando ?? this.guardando,
      );
}

const _sin = Object();

/// El backend rechazó la operación (ya se descartó la solicitud local).
class RechazoSolicitud {
  const RechazoSolicitud(this.mensaje, this.codigos, {this.statusCode});
  final String mensaje;
  final List<String> codigos;
  final int? statusCode;
}

/// Motor de operaciones idempotentes: guarda UUID + cuerpo exacto en disco antes de enviar,
/// consulta por solicitud ante resultados inciertos y reintenta SIEMPRE el mismo cuerpo.
/// Es la misma estrategia que la venta (`PosController`), reutilizada por cobros y devoluciones.
class SolicitudEngine<T> {
  SolicitudEngine({
    required this.store,
    required this.usuarioId,
    required this.enviar,
    required this.consultarPorSolicitud,
    required this.confirmada,
    required this.alConfirmar,
    required this.alRechazar,
    required this.alCambiar,
    required this.codigoReutilizada,
    required this.nombre,
    required this.esta,
  });

  final PendingSaleStore store;
  final int Function() usuarioId;
  final Future<RespuestaApi<T>> Function(Map<String, dynamic> body) enviar;
  final Future<RespuestaApi<T>> Function(String solicitudId) consultarPorSolicitud;

  /// true si la respuesta representa una operación confirmada.
  final bool Function(T data) confirmada;
  final Future<void> Function(T data, VentaPendiente pendiente) alConfirmar;
  final void Function(RechazoSolicitud r) alRechazar;
  final void Function(SolicitudEstado e) alCambiar;
  final String codigoReutilizada;

  /// "el cobro" / "la devolución" y "este cobro" / "esta devolución".
  final String nombre, esta;

  SolicitudEstado _e = const SolicitudEstado();
  SolicitudEstado get estado => _e;
  Timer? _timer;
  int _reintentos = 0;

  void _set(SolicitudEstado e) {
    _e = e;
    alCambiar(e);
  }

  void dispose() => _timer?.cancel();

  bool get ocupado => _e.guardando || _e.consultando;

  /// Recupera una solicitud conservada en disco (p. ej. tras cerrar la app a mitad de operación).
  Future<void> restaurar() async {
    final uid = usuarioId();
    if (uid == 0 || _e.pendiente != null) return;
    final r = await store.leer(uid);
    if (r.venta != null) {
      _set(_e.copyWith(
          pendiente: r.venta, mensaje: 'Hay $nombre conservado con resultado pendiente de confirmación.'));
    } else if (r.corrupto) {
      _set(_e.copyWith(
          mensaje:
              'No se pudo leer $nombre pendiente conservado. No inicie otra operación sin revisar la anterior.'));
    }
  }

  /// Persiste y envía. Devuelve false si no se pudo conservar (entonces NO se envía).
  Future<bool> iniciar(Map<String, dynamic> cuerpo) async {
    final id = const Uuid().v4();
    final p = VentaPendiente(usuarioId: usuarioId(), solicitudId: id, body: {'solicitudId': id, ...cuerpo});
    if (!await store.guardar(p)) return false;
    _reintentos = 0;
    _set(_e.copyWith(pendiente: p, bloqueada: false, mensaje: ''));
    await _enviar(p);
    return true;
  }

  Future<void> reintentar() async {
    final p = _e.pendiente;
    if (p == null || _e.bloqueada || ocupado) return;
    await _enviar(p);
  }

  Future<void> _descartar(VentaPendiente p) async {
    _timer?.cancel();
    _timer = null;
    await store.borrar(p.usuarioId);
    _reintentos = 0;
    _set(_e.copyWith(pendiente: null, mensaje: '', bloqueada: false));
  }

  void _bloquear(String? m) {
    _set(_e.copyWith(
        bloqueada: true,
        mensaje: m ?? 'La solicitud fue reutilizada con contenido diferente y requiere revisión manual.'));
  }

  Future<void> _confirmar(T data, VentaPendiente p) async {
    await _descartar(p);
    await alConfirmar(data, p);
  }

  Future<void> _enviar(VentaPendiente p) async {
    if (_e.guardando || _e.bloqueada) return;
    _timer?.cancel();
    _timer = null;
    _set(_e.copyWith(guardando: true, mensaje: ''));
    RespuestaApi<T>? res;
    ApiException? error;
    try {
      res = await enviar(p.body);
    } on ApiException catch (e) {
      error = e;
    }
    _set(_e.copyWith(guardando: false));

    if (res != null) {
      final d = res.data;
      if (res.success && d != null) {
        await _confirmar(d, p);
        return;
      }
      if (res.codigos.contains(codigoReutilizada)) {
        _bloquear(res.message);
        return;
      }
      await _descartar(p);
      alRechazar(RechazoSolicitud(res.message ?? 'No fue posible completar la operación.', res.codigos));
      return;
    }

    final e = error!;
    if (e.codigos.contains(codigoReutilizada)) {
      _bloquear(e.message);
      return;
    }
    if (e.codigos.contains('CONFLICTO_CONCURRENCIA')) {
      _set(_e.copyWith(mensaje: '${e.message} Se consultará el resultado de la misma solicitud.'));
      await consultar();
      return;
    }
    if (e.statusCode == 400 || e.statusCode == 409) {
      await _descartar(p);
      alRechazar(RechazoSolicitud(e.message, e.codigos, statusCode: e.statusCode));
      return;
    }
    final msg = e.statusCode == 401
        ? 'La sesión debe recuperarse con el mismo usuario para confirmar $esta.'
        : 'Resultado no confirmado. Se conservó el UUID y el cuerpo exacto de $nombre.';
    _set(_e.copyWith(mensaje: msg));
    if (e.statusCode != 401) await consultar();
  }

  Future<void> consultar() async {
    final p = _e.pendiente;
    if (p == null || _e.consultando || _e.guardando) return;
    _set(_e.copyWith(consultando: true));
    try {
      final r = await consultarPorSolicitud(p.solicitudId);
      final d = r.data;
      if (r.success && d != null && confirmada(d)) {
        _set(_e.copyWith(consultando: false));
        await _confirmar(d, p);
        return;
      }
      _set(_e.copyWith(mensaje: r.message ?? 'La solicitud todavía no está confirmada.'));
      _programarReintento();
    } on ApiException catch (e) {
      if (e.codigos.contains(codigoReutilizada) || e.codigos.contains('SOLICITUD_REUTILIZADA')) {
        _bloquear(e.message);
      } else if (e.statusCode == 401) {
        _set(_e.copyWith(mensaje: 'La sesión debe recuperarse con el mismo usuario para confirmar $esta.'));
      } else if (e.statusCode == 403) {
        _set(_e.copyWith(mensaje: e.message));
      } else {
        _set(_e.copyWith(
          mensaje: (e.statusCode == 404 || e.codigos.any((c) => c.endsWith('_NO_CONFIRMADO')))
              ? 'La solicitud aún no está confirmada. Se reintentará el mismo envío.'
              : 'No fue posible consultar la solicitud. Se conservará $nombre pendiente.',
        ));
        _programarReintento();
      }
    } finally {
      _set(_e.copyWith(consultando: false));
    }
  }

  void _programarReintento() {
    final p = _e.pendiente;
    if (p == null || _e.bloqueada || _timer != null) return;
    _reintentos++;
    if (_reintentos > 5) {
      _set(_e.copyWith(mensaje: 'La operación sigue sin confirmarse. Use Reintentar o revise el caso antes de registrar otra.'));
      return;
    }
    const esperas = [2000, 5000, 10000, 20000, 30000];
    _timer = Timer(Duration(milliseconds: esperas[(_reintentos - 1).clamp(0, 4)]), () {
      _timer = null;
      if (_e.pendiente?.solicitudId == p.solicitudId) _enviar(p);
    });
  }
}
