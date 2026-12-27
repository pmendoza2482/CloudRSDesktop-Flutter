/// Códigos de permiso del Administrador (equivalen a las constantes de `seguridad.service.ts`).
/// Los marcados "propuestos" pueden no existir aún en el catálogo del backend: mientras no
/// estén registrados el panel de niveles lo indica y ninguna opción se concede por defecto.
abstract final class PermisosAdmin {
  static const acceder = 'administrador.acceder';
  static const seguridadAdministrar = 'seguridad.administrar';
  static const creditoReportes = 'credito.reportes';
  static const inventarioFisicoConsultar = 'inventario.fisico.consultar';
  static const cotizacionesConsultar = 'cotizaciones.consultar';

  static const basesDeDatos = 'administrador.basesdedatos';
  static const articulos = 'administrador.articulos';
  static const articuloMensajes = 'administrador.articulomensajes';
  static const departamentosCategorias =
      'administrador.departamentoscategorias';
  static const formasPago = 'administrador.formaspago';
  static const impuestos = 'administrador.impuestos';
  static const clientes = 'administrador.clientes';
  static const proveedores = 'administrador.proveedores';
  static const flujoCajaTipos = 'administrador.flujocajatipos';
  static const terminales = 'administrador.terminales';
  static const inventario = 'administrador.inventario';
  static const compras = 'administrador.compras';
  static const salidas = 'administrador.salidas';
  static const ingresos = 'administrador.ingresos';
  static const reportes = 'administrador.reportes';
  static const reporteCompras = 'administrador.reportes.compras';
  static const reporteVentas = 'administrador.reportes.ventas';
  static const reporteVentasResumidas =
      'administrador.reportes.ventasresumidas';
  static const reporteMejoresClientes =
      'administrador.reportes.mejoresclientes';
  static const reporteAnalisisVentas = 'administrador.reportes.analisisventas';
  static const configuracion = 'administrador.configuracion';
  static const notificaciones = 'administrador.notificaciones';

  // Botones de los catálogos (crear / editar / eliminar).
  static const comprasCrear = 'compras.crear';
  static const comprasEditar = 'compras.editar';
  static const comprasEliminar = 'compras.eliminar';
  static const comprasRecibir = 'compras.recibir';
  static const ingresosCrear = 'ingresos.crear';
  static const ingresosEditar = 'ingresos.editar';
  static const ingresosEliminar = 'ingresos.eliminar';
  static const ingresosRecibir = 'ingresos.recibir';
  static const salidasCrear = 'salidas.crear';
  static const salidasEditar = 'salidas.editar';
  static const salidasEliminar = 'salidas.eliminar';
  static const salidasRecibir = 'salidas.recibir';
  static const inventarioFisicoEditar = 'inventario.fisico.editar';
  static const inventarioFisicoCalcular = 'inventario.fisico.calcular';
  static const inventarioFisicoAplicar = 'inventario.fisico.aplicar';
  static const articulosCrear = 'articulos.crear';
  static const articulosEditar = 'articulos.editar';
  static const articulosCopiar = 'articulos.copiar';
  static const articulosEliminar = 'articulos.eliminar';
  static const articuloMensajesCrear = 'articulomensajes.crear';
  static const articuloMensajesEditar = 'articulomensajes.editar';
  static const articuloMensajesEliminar = 'articulomensajes.eliminar';
  static const departamentosCrear = 'departamentos.crear';
  static const departamentosEditar = 'departamentos.editar';
  static const departamentosEliminar = 'departamentos.eliminar';
  static const categoriasCrear = 'categorias.crear';
  static const categoriasEditar = 'categorias.editar';
  static const categoriasEliminar = 'categorias.eliminar';
  static const formasPagoCrear = 'formaspago.crear';
  static const formasPagoEditar = 'formaspago.editar';
  static const formasPagoEliminar = 'formaspago.eliminar';
  static const impuestosCrear = 'impuestos.crear';
  static const impuestosEditar = 'impuestos.editar';
  static const impuestosEliminar = 'impuestos.eliminar';
  static const flujoCajaTiposCrear = 'flujocajatipos.crear';
  static const flujoCajaTiposEditar = 'flujocajatipos.editar';
  static const flujoCajaTiposEliminar = 'flujocajatipos.eliminar';
  static const terminalesCrear = 'terminales.crear';
  static const terminalesEditar = 'terminales.editar';
  static const terminalesEliminar = 'terminales.eliminar';

  static const proveedoresCrear = 'proveedores.crear';
  static const proveedoresEditar = 'proveedores.editar';
  static const proveedoresEliminar = 'proveedores.eliminar';
  static const clientesCrear = 'clientes.crear';
  static const clientesEditar = 'clientes.editar';
  static const clientesEliminar = 'clientes.eliminar';
  static const creditoConsultar = 'credito.consultar';
  static const creditoConfigurar = 'credito.configurar';
}
