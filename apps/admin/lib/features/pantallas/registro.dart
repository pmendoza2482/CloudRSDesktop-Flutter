import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../configuracion/configuracion_page.dart';
import '../dashboard/dashboard_page.dart';
import '../catalogos/departamentos_categorias_page.dart';
import '../catalogos/flujo_caja_tipos_page.dart';
import '../catalogos/formas_pago_page.dart';
import '../catalogos/impuestos_page.dart';
import '../catalogos/mensajes_articulo_page.dart';
import '../catalogos/terminales_page.dart';
import '../articulos/articulos_page.dart';
import '../compras/documentos_page.dart';
import '../inventario/inventario_fisico_page.dart';
import '../reportes/analisis_ventas_page.dart';
import '../reportes/cartera_page.dart';
import '../reportes/reportes_pages.dart';
import '../personas/clientes_page.dart';
import '../personas/proveedores_page.dart';
import '../seguridad/permisos_nivel_page.dart';
import '../seguridad/usuarios_page.dart';
import '../shell/rutas_admin.dart';

/// Pantalla de cada ruta. Las que aún no se migran muestran [PantallaPendiente];
/// al implementar una fase se registra aquí su widget.
Widget pantallaDe(RutaAdmin ruta) => switch (ruta) {
  RutaAdmin.dashboards => const DashboardPage(),
  RutaAdmin.configuracion => const ConfiguracionPage(),
  RutaAdmin.impuestos => const ImpuestosPage(),
  RutaAdmin.formasPago => const FormasPagoPage(),
  RutaAdmin.flujoCajaTipos => const FlujoCajaTiposPage(),
  RutaAdmin.terminales => const TerminalesPage(),
  RutaAdmin.articuloMensajes => const MensajesArticuloPage(),
  RutaAdmin.departamentosCategorias => const DepartamentosCategoriasPage(),
  RutaAdmin.seguridadUsuarios => const UsuariosPage(),
  RutaAdmin.seguridadPermisosNivel => const PermisosNivelPage(),
  RutaAdmin.clientes => const ClientesPage(),
  RutaAdmin.proveedores => const ProveedoresPage(),
  RutaAdmin.compras => const DocumentosPage(tipo: 0),
  RutaAdmin.ingresos => const DocumentosPage(tipo: 2),
  RutaAdmin.salidas => const DocumentosPage(tipo: 3),
  RutaAdmin.articulos => const ArticulosPage(),
  RutaAdmin.inventarioFisico => const InventarioFisicoPage(),
  RutaAdmin.reporteCompras => const ReporteComprasPage(),
  RutaAdmin.reporteVentas => const ReporteVentasPage(),
  RutaAdmin.reporteVentasResumidas => const ReporteVentasResumidasPage(),
  RutaAdmin.reporteMejoresClientes => const ReporteMejoresClientesPage(),
  RutaAdmin.reporteAnalisisVentas => const AnalisisVentasPage(),
  RutaAdmin.reporteCarteraCredito => const ReporteCarteraCreditoPage(),
  _ => PantallaPendiente(ruta: ruta),
};

class PantallaPendiente extends StatelessWidget {
  const PantallaPendiente({super.key, required this.ruta});
  final RutaAdmin ruta;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const FaIcon(
            FontAwesomeIcons.screwdriverWrench,
            size: 36,
            color: Tk.textoSuave,
          ),
          const SizedBox(height: 12),
          Text(
            ruta.titulo,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: Tk.texto,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Esta pantalla aún no está migrada a la versión de escritorio.',
            style: TextStyle(color: Tk.textoSuave),
          ),
        ],
      ),
    );
  }
}
