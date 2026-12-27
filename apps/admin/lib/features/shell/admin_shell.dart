import 'package:cloudrs_core/auth/auth_controller.dart';
import 'package:cloudrs_core/auth/reauth_overlay.dart';
import 'package:cloudrs_core/seguridad/panel_permiso_dialog.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../dashboard/avisos_state.dart';
import '../notificaciones/notificaciones_panel.dart';
import '../dashboard/dashboard_controller.dart';
import '../pantallas/registro.dart';
import 'permisos_admin.dart';
import 'rutas_admin.dart';
import 'shell_state.dart';

/// Layout del Administrador (`AdminLayoutComponent`): topbar con menús, subnav y contenido.
class AdminShell extends ConsumerWidget {
  const AdminShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ruta = ref.watch(rutaActualProvider);
    final auth = ref.watch(authControllerProvider);
    // Como `NavigationEnd` en la web: cada cambio de pantalla renueva los contadores de avisos.
    ref.listen(
      rutaActualProvider,
      (_, _) => ref.read(avisosNotifierProvider.notifier).refrescar(),
    );
    // Al conocerse la configuración (módulos web activos) se vuelven a consultar las categorías web.
    ref.listen(
      modulosWebActivosProvider,
      (_, _) => ref.read(avisosNotifierProvider.notifier).refrescar(),
    );
    return Scaffold(
      backgroundColor: Tk.fondo,
      body: Stack(
        children: [
          Positioned.fill(
            child: Column(
              children: [
                const _Topbar(),
                const _Subnav(),
                Expanded(
                  child: KeyedSubtree(
                    key: ValueKey(ruta),
                    child: pantallaDe(ruta),
                  ),
                ),
              ],
            ),
          ),
          if (auth.sesionExpirada)
            ReautenticacionOverlay(
              key: const ValueKey('reauth'),
              sesionVencida: true,
              loginActual: auth.usuario?.login ?? '',
              onDesbloqueado: () {},
            ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ helpers

/// Acciones comunes de una opción del menú: navegar o (modo seguridad) configurar su permiso.
class _Acciones {
  _Acciones(this.context, this.ref);
  final BuildContext context;
  final WidgetRef ref;

  bool get modoSeguridad => ref.read(modoSeguridadProvider);

  void abrir(RutaAdmin ruta) {
    if (modoSeguridad) return; // en modo seguridad el clic izquierdo no navega
    if (!ref.read(rutaActualProvider.notifier).ir(ruta)) {
      ref
          .read(avisoProvider.notifier)
          .error('No tienes permiso para acceder a ${ruta.titulo}.');
    }
  }

  void configurar(String codigo, String titulo) {
    if (!modoSeguridad) return;
    mostrarPanelNiveles(
      context,
      ref,
      codigo: codigo,
      titulo: titulo,
      alPerderPermiso: ref.read(modoSeguridadProvider.notifier).cerrar,
    );
  }
}

/// Detecta el clic derecho sin consumir el izquierdo y marca la opción configurable.
class _Configurable extends StatelessWidget {
  const _Configurable({
    required this.activo,
    required this.onConfigurar,
    required this.child,
    this.radio = 6,
  });
  final bool activo;
  final VoidCallback onConfigurar;
  final Widget child;
  final double radio;

  @override
  Widget build(BuildContext context) {
    if (!activo) return child;
    return Listener(
      onPointerDown: (e) {
        if (e.buttons == kSecondaryMouseButton) onConfigurar();
      },
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radio),
          border: Border.all(color: Tk.peligro, width: 2),
        ),
        child: child,
      ),
    );
  }
}

// ------------------------------------------------------------------- topbar

class _Topbar extends ConsumerWidget {
  const _Topbar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final modo = ref.watch(modoSeguridadProvider);
    final ruta = ref.watch(rutaActualProvider);
    final tienda = ref.watch(tiendaNombreProvider);
    final a = _Acciones(context, ref);
    final puedeSeg = auth.tiene(PermisosAdmin.seguridadAdministrar);

    _Item item(RutaAdmin r, {String? titulo}) => _Item(
      titulo: titulo ?? r.titulo,
      permiso: r.permisoOpcion,
      activo: ruta == r,
      modo: modo,
      a: a,
      ruta: r,
    );

    return Container(
      height: 52,
      color: Tk.header,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Text(
            tienda.isEmpty ? 'BitTrack' : tienda,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 15,
              letterSpacing: .2,
            ),
          ),
          Container(
            width: 1,
            height: 20,
            margin: const EdgeInsets.symmetric(horizontal: 14),
            color: const Color(0xFF35506F),
          ),
          // Con anchos pequeños la navegación se desplaza en horizontal en lugar de desbordarse.
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _NavLink(
                    texto: 'Dashboards',
                    activo: ruta == RutaAdmin.dashboards,
                    modo: modo,
                    onTap: () => a.abrir(RutaAdmin.dashboards),
                    onConfigurar: () =>
                        a.configurar(PermisosAdmin.acceder, 'Dashboards'),
                  ),
                  _NavMenu(
                    texto: 'Bases de datos',
                    permiso: PermisosAdmin.basesDeDatos,
                    modo: modo,
                    a: a,
                    hijos: [
                      item(RutaAdmin.articulos, titulo: 'Artículos'),
                      item(RutaAdmin.articuloMensajes),
                      item(RutaAdmin.departamentosCategorias),
                      const _Separador(),
                      item(RutaAdmin.formasPago),
                      const _Separador(),
                      item(RutaAdmin.impuestos),
                      const _Separador(),
                      item(RutaAdmin.clientes),
                      const _Separador(),
                      item(RutaAdmin.proveedores),
                      const _Separador(),
                      item(RutaAdmin.flujoCajaTipos),
                      const _Separador(),
                      item(RutaAdmin.terminales),
                    ],
                  ),
                  _NavMenu(
                    texto: 'Inventario',
                    permiso: PermisosAdmin.inventario,
                    modo: modo,
                    a: a,
                    hijos: [
                      item(RutaAdmin.compras),
                      item(RutaAdmin.salidas),
                      item(RutaAdmin.ingresos),
                      if (auth.tiene(
                        PermisosAdmin.inventarioFisicoConsultar,
                      )) ...[
                        const _Separador(),
                        item(RutaAdmin.inventarioFisico),
                      ],
                    ],
                  ),
                  _NavMenu(
                    texto: 'Reportes',
                    permiso: PermisosAdmin.reportes,
                    modo: modo,
                    a: a,
                    hijos: [
                      item(RutaAdmin.reporteCompras, titulo: 'Compras'),
                      _Submenu(
                        titulo: 'Ventas',
                        permiso: PermisosAdmin.reporteVentas,
                        modo: modo,
                        a: a,
                        hijos: [
                          item(RutaAdmin.reporteVentas),
                          item(RutaAdmin.reporteVentasResumidas),
                          item(RutaAdmin.reporteMejoresClientes),
                          const _Separador(),
                          item(RutaAdmin.reporteAnalisisVentas),
                        ],
                      ),
                      if (auth.tiene(PermisosAdmin.creditoReportes))
                        item(RutaAdmin.reporteCarteraCredito),
                    ],
                  ),
                  if (modo || puedeSeg)
                    _NavMenu(
                      texto: 'Seguridad',
                      permiso: PermisosAdmin.seguridadAdministrar,
                      modo: modo,
                      a: a,
                      hijos: [
                        item(RutaAdmin.seguridadUsuarios),
                        item(RutaAdmin.seguridadPermisosNivel),
                      ],
                    ),
                ],
              ),
            ),
          ),
          if (puedeSeg) ...[
            _IconoTop(
              icono: FontAwesomeIcons.shieldHalved,
              tooltip: 'Modo seguridad',
              activo: modo,
              onTap: ref.read(modoSeguridadProvider.notifier).alternar,
            ),
            const SizedBox(width: 6),
          ],
          const _MenuUsuario(),
        ],
      ),
    );
  }
}

class _NavLink extends StatefulWidget {
  const _NavLink({
    required this.texto,
    required this.activo,
    required this.modo,
    required this.onTap,
    required this.onConfigurar,
  });
  final String texto;
  final bool activo, modo;
  final VoidCallback onTap, onConfigurar;

  @override
  State<_NavLink> createState() => _NavLinkState();
}

class _NavLinkState extends State<_NavLink> {
  bool _sobre = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: _Configurable(
        activo: widget.modo,
        onConfigurar: widget.onConfigurar,
        child: MouseRegion(
          onEnter: (_) => setState(() => _sobre = true),
          onExit: (_) => setState(() => _sobre = false),
          child: GestureDetector(
            onTap: widget.onTap,
            child: _NavTexto(
              texto: widget.texto,
              resaltado: widget.activo || _sobre,
            ),
          ),
        ),
      ),
    );
  }
}

class _NavTexto extends StatelessWidget {
  const _NavTexto({
    required this.texto,
    required this.resaltado,
    this.flecha = false,
  });
  final String texto;
  final bool resaltado, flecha;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: resaltado ? Tk.navHover : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            texto,
            style: TextStyle(
              color: resaltado ? Colors.white : Tk.navTexto,
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (flecha) ...[
            const SizedBox(width: 4),
            Icon(
              Icons.arrow_drop_down,
              size: 18,
              color: resaltado ? Colors.white : Tk.navTexto,
            ),
          ],
        ],
      ),
    );
  }
}

/// Dropdown del menú superior. Sus hijos se arman con [_Item], [_Submenu] y [_Separador].
class _NavMenu extends StatelessWidget {
  const _NavMenu({
    required this.texto,
    required this.permiso,
    required this.modo,
    required this.a,
    required this.hijos,
  });
  final String texto, permiso;
  final bool modo;
  final _Acciones a;
  final List<Widget> hijos;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: MenuAnchor(
        style: _estiloMenu,
        menuChildren: hijos,
        builder: (ctx, c, _) => _Configurable(
          activo: modo,
          onConfigurar: () => a.configurar(permiso, texto),
          child: GestureDetector(
            onTap: () => c.isOpen ? c.close() : c.open(),
            child: _NavTexto(texto: texto, resaltado: c.isOpen, flecha: true),
          ),
        ),
      ),
    );
  }
}

final _estiloMenu = MenuStyle(
  backgroundColor: const WidgetStatePropertyAll(Colors.white),
  surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
  elevation: const WidgetStatePropertyAll(8),
  padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 6)),
  shape: WidgetStatePropertyAll(
    RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: const BorderSide(color: Tk.bordeSuave),
    ),
  ),
);

final _estiloItem = ButtonStyle(
  foregroundColor: WidgetStateProperty.resolveWith(
    (s) => s.contains(WidgetState.hovered) ? Tk.primario : Tk.texto,
  ),
  backgroundColor: WidgetStateProperty.resolveWith(
    (s) =>
        s.contains(WidgetState.hovered) ? Tk.primarioSutil : Colors.transparent,
  ),
  textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 13.5)),
  padding: const WidgetStatePropertyAll(
    EdgeInsets.symmetric(horizontal: 14, vertical: 10),
  ),
  minimumSize: const WidgetStatePropertyAll(Size(210, 36)),
);

class _Item extends StatelessWidget {
  const _Item({
    required this.titulo,
    required this.permiso,
    required this.activo,
    required this.modo,
    required this.a,
    required this.ruta,
  });
  final String titulo, permiso;
  final bool activo, modo;
  final _Acciones a;
  final RutaAdmin ruta;

  @override
  Widget build(BuildContext context) {
    return _Configurable(
      activo: modo,
      radio: 0,
      onConfigurar: () => a.configurar(permiso, titulo),
      child: MenuItemButton(
        style: _estiloItem,
        onPressed: () => a.abrir(ruta),
        child: Text(
          titulo,
          style: TextStyle(
            fontWeight: activo ? FontWeight.w600 : FontWeight.w400,
            color: activo ? Tk.primario : null,
          ),
        ),
      ),
    );
  }
}

class _Submenu extends StatelessWidget {
  const _Submenu({
    required this.titulo,
    required this.permiso,
    required this.modo,
    required this.a,
    required this.hijos,
  });
  final String titulo, permiso;
  final bool modo;
  final _Acciones a;
  final List<Widget> hijos;

  @override
  Widget build(BuildContext context) {
    return _Configurable(
      activo: modo,
      radio: 0,
      onConfigurar: () => a.configurar(permiso, 'Reportes de ventas'),
      child: SubmenuButton(
        style: _estiloItem,
        menuStyle: _estiloMenu,
        menuChildren: hijos,
        child: Text(titulo),
      ),
    );
  }
}

class _Separador extends StatelessWidget {
  const _Separador();
  @override
  Widget build(BuildContext context) =>
      const Divider(height: 8, thickness: 1, color: Tk.bordeSuave);
}

class _IconoTop extends StatelessWidget {
  const _IconoTop({
    required this.icono,
    required this.tooltip,
    required this.onTap,
    this.activo = false,
  });
  final FaIconData icono;
  final String tooltip;
  final VoidCallback onTap;
  final bool activo;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: activo ? Colors.white : Colors.transparent,
            border: Border.all(color: const Color(0xFF35506F)),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Center(
            child: FaIcon(
              icono,
              size: 15,
              color: activo ? Tk.primario : Tk.navTexto,
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuUsuario extends ConsumerWidget {
  const _MenuUsuario();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final u = ref.watch(authControllerProvider).usuario;
    final nombre = u?.nombreCompleto ?? '';
    return MenuAnchor(
      style: _estiloMenu,
      alignmentOffset: const Offset(-120, 6),
      menuChildren: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          child: SizedBox(
            width: 200,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  u?.login ?? '',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  nombre,
                  style: const TextStyle(color: Tk.textoSuave, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
        const _Separador(),
        MenuItemButton(
          style: _estiloItem,
          leadingIcon: const FaIcon(
            FontAwesomeIcons.rightFromBracket,
            size: 14,
            color: Tk.peligro,
          ),
          onPressed: () {
            ref.read(authControllerProvider.notifier).cerrarSesion();
            // El siguiente usuario no debe ver datos ni pantalla del anterior.
            ref
              ..invalidate(modoSeguridadProvider)
              ..invalidate(rutaActualProvider)
              ..invalidate(avisosNotifierProvider)
              ..invalidate(dashboardControllerProvider)
              ..invalidate(configuracionGeneralProvider);
          },
          child: const Text(
            'Cerrar sesión',
            style: TextStyle(color: Tk.peligro),
          ),
        ),
      ],
      builder: (ctx, c, _) => _IconoTop(
        icono: FontAwesomeIcons.user,
        tooltip: 'Usuario',
        onTap: () => c.isOpen ? c.close() : c.open(),
      ),
    );
  }
}

// ------------------------------------------------------------------- subnav

class _Subnav extends ConsumerWidget {
  const _Subnav();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ruta = ref.watch(rutaActualProvider);
    final modo = ref.watch(modoSeguridadProvider);
    final a = _Acciones(context, ref);

    Widget link(RutaAdmin r, FaIconData icono) => _SubLink(
      texto: r == RutaAdmin.configuracion ? 'Configuración' : r.titulo,
      icono: icono,
      activo: ruta == r,
      modo: modo,
      onTap: () => a.abrir(r),
      onConfigurar: () => a.configurar(r.permisoOpcion, r.titulo),
    );

    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Tk.bordeSuave)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            link(RutaAdmin.configuracion, FontAwesomeIcons.gear),
            link(RutaAdmin.articulos, FontAwesomeIcons.box),
            link(RutaAdmin.proveedores, FontAwesomeIcons.truck),
            link(RutaAdmin.clientes, FontAwesomeIcons.users),
            link(RutaAdmin.compras, FontAwesomeIcons.cartShopping),
            link(RutaAdmin.ingresos, FontAwesomeIcons.arrowDownLong),
            link(RutaAdmin.salidas, FontAwesomeIcons.arrowUpLong),
            _SubLink(
              texto: 'Notificaciones',
              insignia: ref.watch(estadoAvisosProvider).textoInsignia,
              icono: FontAwesomeIcons.bell,
              activo: false,
              modo: modo,
              onTap: () => NotificacionesPanel.mostrar(context),
              onConfigurar: () =>
                  a.configurar(PermisosAdmin.notificaciones, 'Notificaciones'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SubLink extends StatefulWidget {
  const _SubLink({
    required this.texto,
    required this.icono,
    required this.activo,
    required this.modo,
    required this.onTap,
    required this.onConfigurar,
    this.insignia,
  });
  final String texto;
  final String? insignia;
  final FaIconData icono;
  final bool activo, modo;
  final VoidCallback onTap, onConfigurar;

  @override
  State<_SubLink> createState() => _SubLinkState();
}

class _SubLinkState extends State<_SubLink> {
  bool _sobre = false;

  @override
  Widget build(BuildContext context) {
    final color = widget.activo ? Tk.primario : Tk.textoMedio;
    return _Configurable(
      activo: widget.modo,
      radio: 0,
      onConfigurar: widget.onConfigurar,
      child: MouseRegion(
        onEnter: (_) => setState(() => _sobre = true),
        onExit: (_) => setState(() => _sobre = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: !widget.activo && _sobre
                  ? Tk.superficie2
                  : Colors.transparent,
              border: Border(
                bottom: BorderSide(
                  color: widget.activo ? Tk.primario : Colors.transparent,
                  width: 2,
                ),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                FaIcon(widget.icono, size: 13, color: color),
                const SizedBox(width: 7),
                Text(
                  widget.texto,
                  style: TextStyle(
                    fontSize: 13,
                    color: widget.activo
                        ? Tk.primario
                        : (_sobre ? Tk.texto : Tk.textoMedio),
                    fontWeight: widget.activo
                        ? FontWeight.w600
                        : FontWeight.w500,
                  ),
                ),
                if (widget.insignia != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color:
                          widget.insignia!.contains('*') ||
                              widget.insignia == '?'
                          ? Tk.textoSuave
                          : Tk.peligro,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      widget.insignia!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
