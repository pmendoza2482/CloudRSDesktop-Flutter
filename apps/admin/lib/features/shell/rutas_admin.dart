import 'permisos_admin.dart';

/// Pantallas del Administrador (equivale a `app.routes.ts`).
enum RutaAdmin {
  dashboards('Dashboards', PermisosAdmin.acceder),
  configuracion('Configuración', PermisosAdmin.configuracion, icono: 'gear'),
  articulos('Artículos', PermisosAdmin.articulos),
  articuloMensajes('Mensaje Artículos', PermisosAdmin.articuloMensajes),
  departamentosCategorias(
    'Departamentos y Categorías',
    PermisosAdmin.departamentosCategorias,
  ),
  formasPago('Formas de Pago', PermisosAdmin.formasPago),
  impuestos('Impuestos', PermisosAdmin.impuestos),
  clientes('Clientes', PermisosAdmin.clientes),
  proveedores('Proveedores', PermisosAdmin.proveedores),
  flujoCajaTipos('Flujo de Caja Tipos', PermisosAdmin.flujoCajaTipos),
  terminales('Terminales', PermisosAdmin.terminales),
  compras('Compras', PermisosAdmin.compras),
  ingresos('Ingresos', PermisosAdmin.ingresos),
  salidas('Salidas', PermisosAdmin.salidas),
  inventarioFisico(
    'Inventario físico',
    PermisosAdmin.inventarioFisicoConsultar,
    exige: PermisosAdmin.inventarioFisicoConsultar,
  ),
  cotizaciones(
    'Cotizaciones',
    PermisosAdmin.cotizacionesConsultar,
    exige: PermisosAdmin.cotizacionesConsultar,
  ),
  reporteCompras('Reporte de compras', PermisosAdmin.reporteCompras),
  reporteVentas('Ventas detalladas', PermisosAdmin.reporteVentas),
  reporteVentasResumidas(
    'Ventas resumidas',
    PermisosAdmin.reporteVentasResumidas,
  ),
  reporteMejoresClientes(
    'Mejores clientes',
    PermisosAdmin.reporteMejoresClientes,
  ),
  reporteAnalisisVentas(
    'Análisis de ventas',
    PermisosAdmin.reporteAnalisisVentas,
  ),
  reporteCarteraCredito(
    'Cartera de crédito',
    PermisosAdmin.creditoReportes,
    exige: PermisosAdmin.creditoReportes,
  ),
  seguridadUsuarios(
    'Usuarios',
    PermisosAdmin.seguridadAdministrar,
    exige: PermisosAdmin.seguridadAdministrar,
  ),
  seguridadPermisosNivel(
    'Permisos por nivel',
    PermisosAdmin.seguridadAdministrar,
    exige: PermisosAdmin.seguridadAdministrar,
  );

  const RutaAdmin(this.titulo, this.permisoOpcion, {this.exige, this.icono});

  final String titulo;

  /// Código que se configura con el modo seguridad (clic derecho en la opción del menú).
  final String permisoOpcion;

  /// Permiso adicional a `administrador.acceder` que exige la ruta (`permisoTodosGuard`).
  final String? exige;
  final String? icono;
}
