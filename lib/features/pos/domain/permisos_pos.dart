/// Códigos de permiso del POS (idénticos a `seguridad.service.ts` del frontend web).
abstract final class PermisosPos {
  static const buscarArticulos = 'pos.articulos.buscar';
  static const articuloInfo = 'pos.articulos.info';
  static const diario = 'pos.diario.ver';
  static const cajaAbrir = 'pos.caja.abrir';
  static const cajaCerrar = 'pos.caja.cerrar';
  static const cajaGenerarZ = 'pos.caja.generarZ';
  static const fijarCliente = 'pos.cliente.fijar';
  static const pedidosWeb = 'pos.pedidosweb.ver';
  static const movimientos = 'pos.movimientos.ver';
  static const recuperar = 'pos.ventas.recuperar';
  static const enEspera = 'pos.ventas.enespera';
  static const devoluciones = 'pos.devoluciones.realizar';
  static const cobrar = 'pos.ventas.cobrar';
  static const editarPrecio = 'pos.ventas.editarprecio';
  static const editarCantidad = 'pos.ventas.editarcantidad';
  static const limpiar = 'pos.ventas.limpiar';
  static const seguridadAdministrar = 'seguridad.administrar';
  static const creditoConsultar = 'credito.consultar';
  static const creditoVender = 'credito.vender';
  static const creditoCobrar = 'credito.cobrar';
  static const creditoDevolver = 'credito.devolver';
  static const cotizacionesConsultar = 'cotizaciones.consultar';
  static const cotizacionesCrear = 'cotizaciones.crear';
  static const cotizacionesConvertir = 'cotizaciones.convertir';
}

/// Vista de permisos ya resuelta (equivale a los `puedeXxx` del componente web).
class PermisosPosVista {
  const PermisosPosVista(this._p);
  final Set<String> _p;

  bool _t(String c) => _p.contains(c);

  bool get buscarArticulos => _t(PermisosPos.buscarArticulos);
  bool get articuloInfo => _t(PermisosPos.articuloInfo);
  bool get diario => _t(PermisosPos.diario);
  bool get cajaAbrir => _t(PermisosPos.cajaAbrir);
  bool get cajaCerrar => _t(PermisosPos.cajaCerrar);
  bool get generarZ => _t(PermisosPos.cajaGenerarZ);
  bool get entrarCaja => cajaAbrir || cajaCerrar || generarZ;
  bool get fijarCliente => _t(PermisosPos.fijarCliente);
  bool get pedidosWeb => _t(PermisosPos.pedidosWeb);
  bool get movimientos => _t(PermisosPos.movimientos);
  bool get recuperar => _t(PermisosPos.recuperar);
  bool get enEspera => _t(PermisosPos.enEspera);
  bool get devoluciones => _t(PermisosPos.devoluciones);
  bool get cobrar => _t(PermisosPos.cobrar);
  bool get editarPrecio => _t(PermisosPos.editarPrecio);
  bool get editarCantidad => _t(PermisosPos.editarCantidad);
  bool get limpiar => _t(PermisosPos.limpiar);
  bool get modoSeguridad => _t(PermisosPos.seguridadAdministrar);
  bool get cobrarCredito =>
      _t(PermisosPos.creditoConsultar) && _t(PermisosPos.creditoCobrar);
  bool get devolverCredito =>
      _t(PermisosPos.creditoConsultar) && _t(PermisosPos.creditoDevolver);
  bool get cotizacionesConsultar => _t(PermisosPos.cotizacionesConsultar);
  bool get cotizacionesCrear => _t(PermisosPos.cotizacionesCrear);
}
