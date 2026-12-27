import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import 'package:cloudrs_core/providers.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/avisos_host.dart';
import 'package:cloudrs_core/auth/auth_controller.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import '../application/pos_controller.dart';
import '../application/pos_state.dart';
import '../domain/permisos_pos.dart';
import 'actions_bar.dart';
import '../domain/cart_line.dart';
import 'cart_table.dart';
import 'dialogs/articulo_dialogs.dart';
import 'diario_page.dart';
import 'dialogs/buscar_dialog.dart';
import 'dialogs/caja_dialogs.dart';
import 'dialogs/cotizaciones_dialogs.dart';
import 'dialogs/credito_dialogs.dart';
import '../application/credito_controller.dart';
import 'package:cloudrs_core/auth/reauth_overlay.dart';
import 'dialogs/cobro_dialogs.dart';
import 'dialogs/pedidos_web_dialogs.dart';
import 'dialogs/recuperar_dialogs.dart';
import 'dialogs/seguridad_dialogs.dart';
import 'dialogs/series_dialog.dart';
import 'pending_alerts.dart';
import 'pos_header.dart';
import 'totals_panel.dart';

class PosPage extends ConsumerStatefulWidget {
  const PosPage({super.key});

  @override
  ConsumerState<PosPage> createState() => _PosPageState();
}

class _PosPageState extends ConsumerState<PosPage> {
  final _codigo = TextEditingController();
  final _codigoFoco = FocusNode();
  bool _escaneando = false;

  @override
  void initState() {
    super.initState();
    final terminal = ref.read(appConfigProvider).requireValue.terminalNumero!;
    final ctrl = ref.read(posControllerProvider.notifier);
    ctrl.confirmarUi = _confirmar;
    Future.microtask(() async {
      await ctrl.iniciar(terminal);
      // Recupera cobros/devoluciones de crédito que quedaron a medias en disco.
      await ref.read(cobroCreditoProvider.notifier).restaurar();
      await ref.read(devolucionCreditoProvider.notifier).restaurar();
    });
  }

  @override
  void dispose() {
    _codigo.dispose();
    _codigoFoco.dispose();
    super.dispose();
  }

  Future<bool> _confirmar({
    required String titulo,
    required String mensaje,
    String confirmar = 'Aceptar',
    String cancelar = 'Cancelar',
    bool advertencia = false,
  }) => confirmarDialogo(
    context,
    titulo: titulo,
    mensaje: mensaje,
    confirmar: confirmar,
    cancelar: cancelar,
    advertencia: advertencia,
  );

  Future<void> _escanear() async {
    if (_escaneando) return;
    setState(() => _escaneando = true);
    final agregado = await ref
        .read(posControllerProvider.notifier)
        .agregarPorCodigo(_codigo.text, _confirmar);
    if (!mounted) return;
    setState(() => _escaneando = false);
    if (agregado) _codigo.clear();
    _codigoFoco.requestFocus();
  }

  PosController get _ctrl => ref.read(posControllerProvider.notifier);

  /// F2: buscar y agregar un artículo.
  Future<void> _buscarArticulo() async {
    final a = await mostrarBuscarArticulo(context, ref);
    if (a == null || !mounted) return;
    _codigo.text = a.codigo;
    await _escanear();
  }

  /// F7: sin cliente abre el buscador; con cliente lo quita.
  Future<void> _clienteClick() async {
    if (ref.read(posControllerProvider).cliente != null) {
      _ctrl.quitarCliente();
      return;
    }
    final c = await mostrarBuscarCliente(context, ref);
    if (c != null) _ctrl.fijarCliente(c);
  }

  Future<void> _cobrar() async {
    if (!await _ctrl.abrirCobro() || !mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const CobrarDialog(),
    );
  }

  /// F4: visor de diarios del lote actual.
  void _abrirDiario() {
    final lote = ref.read(posControllerProvider).loteId;
    if (lote == 0) {
      ref
          .read(avisoProvider.notifier)
          .error('No existe lote para consultar diario.');
      return;
    }
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => DiarioPage(loteId: lote)));
  }

  /// F5: abrir/cerrar lote (el modal exige algún permiso de caja).
  Future<void> _abrirLote() async {
    final p = PermisosPosVista(ref.read(authControllerProvider).permisos);
    if (!p.entrarCaja) {
      ref
          .read(avisoProvider.notifier)
          .error(
            'No tienes permiso para gestionar caja (pos.caja.abrir, pos.caja.cerrar o pos.caja.generarZ).',
          );
      return;
    }
    await mostrarLoteDialog(context);
  }

  /// F10: retiro/gasto de efectivo → cobro del movimiento.
  Future<void> _movimientos() async {
    if (ref.read(posControllerProvider).guardandoVenta) return;
    final seguir = await mostrarFlujoMovimiento(context, ref);
    if (!seguir || !mounted) return;
    if (!await _ctrl.abrirCobroMovimiento() || !mounted) {
      _ctrl.cancelarMovimiento();
      return;
    }
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const CobrarDialog(),
    );
    if (mounted) _codigoFoco.requestFocus();
  }

  Future<void> _recuperar() async {
    await mostrarRecuperar(context);
    if (mounted) _codigoFoco.requestFocus();
  }

  Future<void> _enEspera() async {
    if (!await _ctrl.puedePonerEnEspera() || !mounted) return;
    await mostrarEnEspera(context);
    if (mounted) _codigoFoco.requestFocus();
  }

  /// F9: bloquea el POS (sin permiso a propósito: es donde se cambia de usuario).
  void _bloquear() {
    if (!_ctrl.bloquear()) {
      ref
          .read(avisoProvider.notifier)
          .advertencia(
            'Hay una venta en proceso. Espere a que termine para bloquear.',
          );
    }
  }

  Future<void> _verInfo(CartLine d) => showDialog<void>(
    context: context,
    builder: (_) => ArticuloInfoDialog(linea: d),
  );

  bool _seriesAbierto = false;

  Future<void> _abrirSeries(CartLine d) async {
    if (_seriesAbierto) return;
    _seriesAbierto = true;
    await showDialog<void>(
      context: context,
      builder: (_) => SeriesDialog(linea: d),
    );
    _seriesAbierto = false;
    if (mounted) _ctrl.cerrarSeries();
    _codigoFoco.requestFocus();
  }

  Future<void> _pedidosWeb() async {
    await mostrarPedidosWeb(context);
    if (mounted) _codigoFoco.requestFocus();
  }

  /// Modo seguridad (clic derecho): abre el panel de niveles del permiso del control.
  Future<void> _configurar(String codigo, String titulo) => mostrarPanelPermiso(context, ref, codigo, titulo);

  Future<void> _abrirCotizaciones({bool crear = false}) async {
    final r = await _ctrl.prepararCotizaciones(crear: crear);
    if (!r.abrir || !mounted) return;
    await mostrarCotizaciones(context, borrador: r.borrador, lineas: List.of(ref.read(posControllerProvider).lineas));
    if (mounted) _codigoFoco.requestFocus();
  }

  Future<void> _menu() async {
    final salir = await _confirmar(
      titulo: 'Cerrar sesión',
      mensaje: 'Se cerrará la sesión del usuario actual. El carrito en curso se descartará. ¿Desea continuar?',
      confirmar: 'Cerrar sesión',
      advertencia: true,
    );
    if (salir) ref.read(authControllerProvider.notifier).cerrarSesion();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(posControllerProvider);
    final auth = ref.watch(authControllerProvider);
    final cfg = ref.watch(appConfigProvider).requireValue;
    final p = PermisosPosVista(auth.permisos);
    final ctrl = ref.read(posControllerProvider.notifier);

    // Eventos de UI emitidos por el controlador.
    ref.listen<TransaccionOk?>(
      posControllerProvider.select((x) => x.transaccionOk),
      (prev, next) {
        if (next != null && prev == null) {
          // Cierra el modal de cobro (y cualquier otro) y muestra el resultado.
          Navigator.of(context).popUntil((r) => r.isFirst);
          showDialog<void>(
            context: context,
            barrierDismissible: false,
            builder: (_) => const TransaccionOkDialog(),
          );
        }
      },
    );
    // Si el usuario pierde seguridad.administrar mientras el modo está activo, el modo se cierra.
    ref.listen<bool>(
      authControllerProvider.select((x) => x.tiene(PermisosPos.seguridadAdministrar)),
      (prev, next) {
        if (!next) ctrl.cerrarModoSeguridad();
      },
    );
    ref.listen<bool>(authControllerProvider.select((x) => x.sesionExpirada), (
      prev,
      next,
    ) {
      // Los diálogos abiertos taparían la reautenticación: se cierran (la venta pendiente está en disco).
      if (next) Navigator.of(context).popUntil((r) => r.isFirst);
    });
    ref.listen<CartLine?>(posControllerProvider.select((x) => x.lineaSeries), (
      prev,
      next,
    ) {
      if (next != null) _abrirSeries(next);
    });
    ref.listen<MensajeArticulo?>(
      posControllerProvider.select((x) => x.mensajeArticulo),
      (prev, next) {
        if (next == null) return;
        ctrl.consumirMensajeArticulo();
        mostrarMensajeArticulo(context, next.titulo, next.mensaje);
      },
    );

    final atajos = <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.f2): () {
        if (p.buscarArticulos) _buscarArticulo();
      },
      const SingleActivator(LogicalKeyboardKey.f4): () {
        if (p.diario) _abrirDiario();
      },
      const SingleActivator(LogicalKeyboardKey.f5): _abrirLote,
      const SingleActivator(LogicalKeyboardKey.f7): () {
        if (p.fijarCliente) _clienteClick();
      },
      const SingleActivator(LogicalKeyboardKey.f8): () {
        if (p.pedidosWeb) _pedidosWeb();
      },
      const SingleActivator(LogicalKeyboardKey.f9): _bloquear,
      const SingleActivator(LogicalKeyboardKey.f10): () {
        if (p.movimientos) _movimientos();
      },
      const SingleActivator(LogicalKeyboardKey.f11): () {
        if (p.recuperar) _recuperar();
      },
      const SingleActivator(LogicalKeyboardKey.f12): () {
        if (p.devoluciones) ctrl.alternarDevolucion();
      },
    };

    String sinPermiso(bool ok, String codigo) =>
        ok ? '' : 'Sin permiso ($codigo)';

    final acciones = <AccionPos>[
      AccionPos(
        hint: 'F2',
        texto: 'Buscar',
        configurar: () => _configurar(PermisosPos.buscarArticulos, 'Buscar artículo'),
        habilitada: p.buscarArticulos,
        tooltip: p.buscarArticulos
            ? 'Buscar artículo'
            : sinPermiso(false, PermisosPos.buscarArticulos),
        onTap: _buscarArticulo,
      ),
      AccionPos(
        hint: 'F4',
        texto: 'Diario',
        configurar: () => _configurar(PermisosPos.diario, 'Diario'),
        habilitada: p.diario,
        tooltip: p.diario ? 'Diario' : sinPermiso(false, PermisosPos.diario),
        onTap: _abrirDiario,
      ),
      AccionPos(
        hint: 'F5',
        texto: 'Abrir/Cerrar',
        configurar: () => mostrarChooserCaja(context, ref),
        habilitada: p.entrarCaja,
        tooltip: p.entrarCaja ? 'Abrir/Cerrar' : 'Sin permiso (pos.caja.abrir, pos.caja.cerrar o pos.caja.generarZ)',
        onTap: _abrirLote,
      ),
      AccionPos(
        hint: 'F7',
        texto: s.cliente != null ? 'Quitar Cliente' : 'Fijar Cliente',
        configurar: () => _configurar(PermisosPos.fijarCliente, 'Fijar Cliente'),
        habilitada: p.fijarCliente,
        tooltip: p.fijarCliente
            ? (s.cliente != null ? 'Quitar Cliente' : 'Fijar Cliente')
            : sinPermiso(false, PermisosPos.fijarCliente),
        onTap: _clienteClick,
      ),
      AccionPos(
        hint: 'F8',
        texto: 'Pedidos Web',
        configurar: () => _configurar(PermisosPos.pedidosWeb, 'Pedidos Web'),
        habilitada: p.pedidosWeb,
        tooltip: p.pedidosWeb
            ? 'Pedidos Web'
            : sinPermiso(false, PermisosPos.pedidosWeb),
        onTap: _pedidosWeb,
      ),
      AccionPos(
        hint: 'F9',
        texto: 'Bloquear',
        tooltip: 'Bloquear POS y cambiar de usuario',
        onTap: _bloquear,
      ),
      AccionPos(
        hint: 'F10',
        texto: 'Movimientos',
        configurar: () => _configurar(PermisosPos.movimientos, 'Movimientos'),
        habilitada: p.movimientos,
        tooltip: p.movimientos
            ? 'Movimientos'
            : sinPermiso(false, PermisosPos.movimientos),
        onTap: _movimientos,
      ),
      AccionPos(
        hint: 'F11',
        texto: 'Recuperar',
        configurar: () => _configurar(PermisosPos.recuperar, 'Recuperar'),
        habilitada: p.recuperar,
        tooltip: p.recuperar
            ? 'Recuperar'
            : sinPermiso(false, PermisosPos.recuperar),
        onTap: _recuperar,
      ),
      AccionPos(
        icono: FontAwesomeIcons.pause,
        texto: 'En espera',
        configurar: () => _configurar(PermisosPos.enEspera, 'Facturas en espera'),
        habilitada: p.enEspera,
        tooltip: p.enEspera
            ? 'Poner en espera'
            : sinPermiso(false, PermisosPos.enEspera),
        onTap: _enEspera,
      ),
      AccionPos(
        hint: 'F12',
        texto: 'Devolución',
        configurar: () => _configurar(PermisosPos.devoluciones, 'Devolución'),
        habilitada: p.devoluciones,
        activa: s.modoDevolucion,
        tooltip: p.devoluciones
            ? 'Devolución'
            : sinPermiso(false, PermisosPos.devoluciones),
        onTap: ctrl.alternarDevolucion,
      ),
      AccionPos(
        icono: FontAwesomeIcons.rotateLeft,
        texto: 'Devolver crédito',
        configurar: () => _configurar(PermisosPos.creditoDevolver, 'Devolver crédito'),
        habilitada: !s.loteCobrarBloqueado && p.devolverCredito,
        tooltip: p.devolverCredito
            ? 'Devolver una venta realizada a crédito'
            : 'Sin permiso (credito.consultar y credito.devolver)',
        onTap: () => mostrarDevolucionCredito(context, ref),
      ),
      AccionPos(
        icono: FontAwesomeIcons.handHoldingDollar,
        texto: 'Pagar crédito',
        configurar: () => _configurar(PermisosPos.creditoCobrar, 'Pagar crédito'),
        habilitada: !s.loteCobrarBloqueado && p.cobrarCredito,
        tooltip: p.cobrarCredito
            ? 'Pagar crédito'
            : 'Sin permiso (credito.consultar y credito.cobrar)',
        onTap: () => mostrarCobroCredito(context, ref),
      ),
      AccionPos(
        icono: FontAwesomeIcons.fileCirclePlus,
        texto: 'Guardar cotización',
        configurar: () => _configurar(PermisosPos.cotizacionesCrear, 'Guardar cotización'),
        habilitada: p.cotizacionesCrear,
        tooltip: p.cotizacionesCrear
            ? 'Guardar cotización'
            : sinPermiso(false, PermisosPos.cotizacionesCrear),
        onTap: () => _abrirCotizaciones(crear: true),
      ),
      AccionPos(
        icono: FontAwesomeIcons.fileLines,
        texto: 'Cotizaciones',
        configurar: () => _configurar(PermisosPos.cotizacionesConsultar, 'Cotizaciones'),
        habilitada: p.cotizacionesConsultar,
        tooltip: p.cotizacionesConsultar
            ? 'Cotizaciones'
            : sinPermiso(false, PermisosPos.cotizacionesConsultar),
        onTap: () => _abrirCotizaciones(),
      ),
      AccionPos(
        icono: FontAwesomeIcons.eraser,
        texto: 'Limpiar',
        configurar: () => _configurar(PermisosPos.limpiar, 'Limpiar'),
        habilitada: p.limpiar && !s.guardandoVenta,
        tooltip: p.limpiar
            ? 'Limpiar el POS y dejarlo en su estado inicial'
            : sinPermiso(false, PermisosPos.limpiar),
        onTap: () => ctrl.limpiar(_confirmar),
      ),
    ];

    final cubierto = s.bloqueado || auth.sesionExpirada;

    return CallbackShortcuts(
      bindings: cubierto || s.modoSeguridad ? const {} : atajos,
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: Stack(
            children: [
              Positioned.fill(
                child: Column(
                  children: [
                    PosHeader(
                      titulo: s.tituloHeader,
                      tienda: s.tienda,
                      usuario: auth.usuario?.nombreCompleto ?? '',
                      terminalNumero: cfg.terminalNumero!,
                      ahorro: s.ahorro,
                      modoDevolucion: s.modoDevolucion,
                      onMenu: _menu,
                      onModoSeguridad: p.modoSeguridad ? ctrl.alternarModoSeguridad : null,
                      modoSeguridadActivo: s.modoSeguridad,
                    ),
                    Expanded(child: _cuerpo(s, p, acciones, ctrl)),
                  ],
                ),
              ),
              if (cubierto)
                ReautenticacionOverlay(
                  key: ValueKey(auth.sesionExpirada),
                  sesionVencida: auth.sesionExpirada,
                  loginActual: auth.usuario?.login ?? '',
                  onDesbloqueado: ctrl.desbloquear,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cuerpo(
    PosState s,
    PermisosPosVista p,
    List<AccionPos> acciones,
    PosController ctrl,
  ) {
    if (s.arranque != PosArranque.listo) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Align(
          alignment: Alignment.topCenter,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFDF3DC),
              border: Border.all(color: const Color(0xFFEBD08A)),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    s.mensajeBloqueo,
                    style: const TextStyle(color: Color(0xFF6B4800)),
                  ),
                ),
                if (s.arranque == PosArranque.bloqueado)
                  TextButton(
                    onPressed: () => ctrl.iniciar(
                      ref.read(appConfigProvider).requireValue.terminalNumero!,
                    ),
                    child: const Text('Reintentar'),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    final cobroSol = ref.watch(cobroCreditoProvider.select((x) => x.solicitud));
    final devSol = ref.watch(devolucionCreditoProvider.select((x) => x.solicitud));
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (s.cotizacionCargando)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                        color: const Color(0xFFE6F1FB),
                        border: Border.all(color: const Color(0xFFB9D6EF)),
                        borderRadius: BorderRadius.circular(6)),
                    child: const Text('Preparando cotización…', style: TextStyle(color: Color(0xFF124C80))),
                  ),
                _toolbar(),
                const SizedBox(height: 12),
                Expanded(
                  child: CartTable(
                    lineas: s.lineas,
                    puedeInfo: p.articuloInfo,
                    puedeEditarCantidad: p.editarCantidad,
                    puedeEditarPrecio: p.editarPrecio,
                    onInfo: _verInfo,
                    onIncrementar: (d) => ctrl.incrementar(d, _confirmar),
                    onDecrementar: (d) => ctrl.decrementar(d, _confirmar),
                    onCantidad: (d, v) => ctrl.setCantidad(d, v, _confirmar),
                    onPrecio: ctrl.confirmarPrecio,
                    onQuitar: ctrl.quitarLinea,
                    modoSeguridad: s.modoSeguridad,
                    onConfigurar: _configurar,
                  ),
                ),
                const SizedBox(height: 12),
                ActionsBar(acciones: acciones, modoSeguridad: s.modoSeguridad),
              ],
            ),
          ),
          const SizedBox(width: 16),
          SizedBox(
            width: 320,
            child: SingleChildScrollView(
              child: TotalsPanel(
                subtotal: s.subtotal,
                impuesto: s.impuesto,
                total: s.total,
                modoDevolucion: s.modoDevolucion,
                cobrarHabilitado: !s.loteCobrarBloqueado && p.cobrar,
                cobrarTooltip: p.cobrar
                    ? ''
                    : 'Sin permiso (pos.ventas.cobrar)',
                modoSeguridad: s.modoSeguridad,
                configurarCobrar: () => _configurar(PermisosPos.cobrar, 'Cobrar'),
                onCobrar: _cobrar,
                alertas: [
                  if (s.ventaPendiente != null)
                    AlertaVentaPendiente(
                      solicitudId: s.ventaPendiente!.solicitudId,
                      mensaje: s.ventaMensaje,
                      ocupado:
                          s.ventaConsultando ||
                          s.guardandoVenta ||
                          s.ventaBloqueada,
                      onConsultar: ctrl.consultarPendiente,
                      onReintentar: ctrl.reintentarPendiente,
                    ),
                  if (cobroSol.pendiente != null)
                    AlertaVentaPendiente(
                      titulo: 'Cobro de crédito',
                      reintentar: 'Reintentar mismo cobro',
                      solicitudId: cobroSol.pendiente!.solicitudId,
                      mensaje: cobroSol.mensaje,
                      ocupado: cobroSol.consultando || cobroSol.guardando || cobroSol.bloqueada,
                      onConsultar: ref.read(cobroCreditoProvider.notifier).consultarPendiente,
                      onReintentar: ref.read(cobroCreditoProvider.notifier).reintentarPendiente,
                    ),
                  if (devSol.pendiente != null)
                    AlertaVentaPendiente(
                      titulo: 'Devolución de crédito',
                      reintentar: 'Reintentar misma devolución',
                      solicitudId: devSol.pendiente!.solicitudId,
                      mensaje: devSol.mensaje,
                      ocupado: devSol.consultando || devSol.guardando || devSol.bloqueada,
                      onConsultar: ref.read(devolucionCreditoProvider.notifier).consultarPendiente,
                      onReintentar: ref.read(devolucionCreditoProvider.notifier).reintentarPendiente,
                    ),
                ],
                mensajeAbajo: s.loteCobrarBloqueado
                    ? s.loteMensaje
                    : (!p.cobrar
                          ? 'Sin permiso para cobrar (pos.ventas.cobrar)'
                          : null),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _toolbar() {
    final s = ref.watch(posControllerProvider);
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              const Text(
                'Artículo',
                style: TextStyle(fontSize: 13.6, color: Tk.textoMedio),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: SizedBox(
                  height: 36,
                  child: TextField(
                    controller: _codigo,
                    focusNode: _codigoFoco,
                    autofocus: true,
                    enabled: !_escaneando,
                    onSubmitted: (_) => _escanear(),
                    decoration: const InputDecoration(
                      hintText: 'Buscar / escanear',
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        _InfoCliente(
          etiqueta: 'Cliente:',
          valor: s.cliente?.numeroCuenta.isNotEmpty == true
              ? s.cliente!.numeroCuenta
              : '---',
          sub: s.cliente?.nombreCompleto ??
              (s.cotizacionPos?.cotizacion.nombreCliente ?? 'Sin cliente'),
        ),
        if (s.cotizacionPos != null) ...[
          const SizedBox(width: 16),
          _InfoCliente(
            etiqueta: 'Cotización:',
            valor: s.cotizacionPos!.cotizacion.numero,
            sub: '',
            extra: [
              if (s.cotizacionConflictos.isNotEmpty)
                Tooltip(
                  message: s.cotizacionConflictos.join('\n'),
                  child: const FaIcon(FontAwesomeIcons.triangleExclamation, size: 13, color: Tk.bootstrapDanger),
                ),
              if (ref.read(posControllerProvider.notifier).cotizacionModificada)
                Tooltip(
                  message: 'El carrito difiere de la cotización; la venta se registrará sin convertirla',
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(color: const Color(0xFFFFC107), borderRadius: BorderRadius.circular(4)),
                    child: const Text('Modificada', style: TextStyle(fontSize: 11, color: Colors.black)),
                  ),
                ),
            ],
          ),
        ],
        if (s.idRecuperacion != null) ...[
          const SizedBox(width: 16),
          _InfoCliente(
            etiqueta: 'Ref.:',
            valor: s.referenciaRecuperacion,
            sub: '',
          ),
        ],
      ],
    );
  }
}

class _InfoCliente extends StatelessWidget {
  const _InfoCliente({
    required this.etiqueta,
    required this.valor,
    required this.sub,
    this.extra = const [],
  });
  final String etiqueta, valor, sub;
  final List<Widget> extra;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          etiqueta,
          style: const TextStyle(fontSize: 12.8, color: Tk.textoSuave),
        ),
        Text(valor, style: const TextStyle(fontWeight: FontWeight.w600)),
        if (extra.isEmpty)
          Text(sub, style: const TextStyle(fontSize: 12.8, color: Tk.verde))
        else
          Row(mainAxisSize: MainAxisSize.min, children: [
            for (final w in extra) Padding(padding: const EdgeInsets.only(right: 4), child: w),
          ]),
      ],
    );
  }
}
