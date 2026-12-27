# Migración del módulo Administración (Angular → Flutter escritorio)

Monorepo (Dart workspace):

```
packages/cloudrs_core/   tema, API, sesión, login, setup, reauth, permisos/seguridad, diálogos, ventana
apps/pos/                CloudRS POS            (cloudrs_pos.exe)
apps/admin/              CloudRS Administrador  (cloudrs_admin.exe)
```

Comandos (desde `apps/pos` o `apps/admin`): `flutter analyze`, `flutter test`, `flutter build windows --release`.
`flutter pub get` se puede ejecutar en la raíz.

## Reglas
- Login y sesión **independientes** por app (tokens solo en memoria). La URL del backend se comparte
  (`%PROGRAMDATA%\CloudRS\POS\config.json`); el número de caja es solo del POS.
- Cada app declara su permiso de acceso (`accesoModuloProvider`): POS `pos.acceder`, Admin `administrador.acceder`.
- Código compartido solo en `cloudrs_core`; nada de `core` depende de un módulo.
- Exportar a Excel/PDF de reportes: al final (decisión del usuario).
- Instalador (Inno Setup, dos accesos directos): se decide al terminar.

## Fases
- [x] **Fase 1 – Base**: monorepo, `cloudrs_core`, POS movido a `apps/pos`, `apps/admin` con login propio, shell
  (topbar con menús, subnav, usuario/cerrar sesión, modo seguridad con panel de niveles, reautenticación), guards por ruta.
  Todas las pantallas son `PantallaPendiente` (se registran en `features/pantallas/registro.dart`).
- [x] **Fase 2 – Dashboards y Configuración**:
  - Dashboard: accesos rápidos, tarjetas "Requiere atención" (contadores de reposición, compras por recibir, cotizaciones por
    vencer y pedidos web, con la misma lógica de total parcial/desactualizado/403 de la web), ventas del periodo
    (Hoy / 7 días / mes, variación vs periodo anterior, tendencia y ventas por departamento).
  - Insignia de Notificaciones en la subnav y renovación de contadores en cada cambio de pantalla.
  - Configuración: datos de la tienda, opciones de pago/venta/web/tributarias, costos y etiquetas personalizadas (A/P/C).
    Al guardar se reenvía el DTO completo (conserva campos no editables) y se refresca el header.
  - Diferencias con la web: no se incluyen "Terminal" ni "Señal de conexión del POS" (en escritorio la caja se configura en el
    POS); el clic en una tarjeta de atención avisa que Notificaciones se migra después.
- [x] **Fase 3 – Catálogos simples** (impuestos, formas de pago, flujo de caja tipos, departamentos/categorías, terminales, mensaje artículos):
  - Componente común `CatalogoPage<T>` (`apps/admin/lib/ui/catalogo/`): barra Nuevo/Propiedades/Eliminar con modo seguridad (borde rojo + clic derecho → niveles del permiso `<catálogo>.crear|editar|eliminar`), búsqueda con retardo de 300 ms, orden en cliente, selección de fila y paginación servidor ("Página X de Y (Total: N)").
  - API en `data/catalogos_repository.dart` (mensajes de error = mensaje del backend + detalle de `errors`, como la web).
  - Igual que la web: Formas de pago solo se edita (crédito apaga "Mostrar en Web"); Departamentos/Categorías: Propiedades es de solo lectura y Eliminar no actúa; solo Mensaje Artículos elimina (DELETE, confirmación; 409 muestra el mensaje del servidor).
  - Diferencia intencional: Terminales lista las impresoras **realmente instaladas** (`printing`), la web mostraba una lista de ejemplo.
- [x] **Fase 4 – Seguridad** (usuarios, permisos por nivel):
  - Usuarios (`features/seguridad/usuarios_page.dart`): listado/búsqueda por nombres y apellidos, alta (nivel sin valor por defecto, confirmación de contraseña nunca se envía) y edición en dos secciones independientes (datos: exactamente 4 campos; nivel). Si el usuario editado es el propio y pierde `seguridad.administrar`, se refrescan permisos y se sale al Dashboard. Los botones no son configurables con modo seguridad (igual que la web); "Eliminar" no actúa.
  - Permisos por nivel (`permisos_nivel_page.dart`): catálogo agrupado por módulo, nivel 0 con `administrador.acceder` y `seguridad.administrar` obligatorios, permisos inactivos solo se pueden retirar, filtro que solo oculta (se envía todo lo marcado), aviso de cambios sin guardar, 409 muestra el mensaje del servidor sin pisar la selección.
  - API en `data/seguridad_admin_repository.dart` (mensajes de error: `message`+`errors`, ValidationProblemDetails o texto por código HTTP).
- [x] **Fase 5 – Clientes y proveedores** (con un resto en Fase 5b):
  - Proveedores: General / Artículos (asociados, con búsqueda y tamaño de página) / Adicional (15 campos personalizados con etiquetas tipo 'P').
  - Clientes: General (+ totales) / Histórico (artículos vendidos) / Adicional (etiquetas tipo 'C') / Crédito (configuración que viaja en el PUT con `creditoVersion`, 409 = conflicto con botón Recargar; facturas pendientes y abonos en solo consulta). Permisos `credito.consultar` y `credito.configurar` como en la web.
  - Componentes nuevos: `PestanasForm`, `CampoFecha`, `PersonalizadosTab`, `CampoLectura`, `AlertaCat`; repositorios `api_base.dart` (utilidades comunes) y `personas_repository.dart`.
  - **Fase 5b (pendiente, ligada a caja/POS)**: ver factura de una venta desde el histórico, anular abonos (exige caja abierta), devoluciones de ventas a crédito, estado de cuenta, y los atajos "Cobrar/Devolver" que abren el POS.
- [ ] Fase 6 – Artículos, Compras/Ingresos/Salidas, Inventario físico, Cotizaciones
  - [x] **6a Artículos**: listado (código, descripción, disponible/física/reservada, precio), Nuevo (selector Estándar/Servicio/Serie), Propiedades, Copiar; pestañas General, Serie y garantía (series asociadas), Proveedores (relación en edición / proveedor en alta), Adicional (etiquetas `/Articulos/ObtenerEtiquetas`), Especial (mensaje de artículo), Movimientos (filtros y totales) y Web (si hay módulos web). Guardar = crear/actualizar + `PUT seguimiento-series`; si ese paso falla queda "configuración pendiente" y Guardar reintenta solo el seguimiento. Eliminar no tiene acción (igual que la web).
    - Diferencias a propósito: al abrir Propiedades se conserva la categoría (la web la borra al cargar); la subida de imagen y los enlaces a OC/factura/hoja de inventario de Movimientos quedan como texto (dependen de fases 5b/6b/6c).
  - [x] **6b Compras / Ingresos / Salidas** (una sola pantalla `DocumentosPage(tipo 0/2/3)`, como `/compras?tipo=`): listado con filtro Abiertas/Cerradas, Nuevo, Propiedades (solo lectura si está cerrada o ya recibió mercancía), Recibir orden / Procesar salida. Alta por código con proveedor (aviso si el artículo no está asociado), búsqueda de artículos, líneas editables con importe/impuesto/totales y validación de seguimiento de series y garantía antes de guardar. Recepción: saldo, historial, captura de series por unidad, referencia, comprobante y consulta por ID; la entrega queda conservada con su UUID para reintentar idéntica si el resultado es incierto (en memoria durante la sesión; la web la guarda en `sessionStorage`). Eliminar no tiene acción (igual que la web).
    - Pendiente: el visor de documento/OC desde Movimientos de Artículos y los contadores de avisos tras recibir.
  - [x] **6c Inventario físico** (Cotizaciones se excluyen a propósito: se hacen en el POS). Listado con búsqueda y orden; hoja con captura por código (Enter) o búsqueda de artículos (rechaza servicios y duplicados, máx. 10 000 líneas), conteos decimales ≥ 0 con pendientes, Guardar/Aceptar, Calcular (confirmación; guarda antes si hay cambios), vista de discrepancias con resumen y filtro «Ocultar sin discrepancias», Volver a contar y Aplicar inventario (confirmación irreversible). Control de concurrencia por `version`: ante 409 se muestra el mensaje y se recarga la hoja; si al aplicar hay 409 se ofrece Recalcular (nunca recalcula y aplica solo). Pendiente para Fase 7 (Excel/PDF): importar conteos desde Excel y descargar plantilla.
- [x] **Fase 7 – Reportes y exportación Excel/PDF**
  - Marco común `features/reportes/` (`ReportePagina` + `ConfigReporte`): panel de parámetros (añadir/quitar, And/Or, fechas con operador), Generar/Limpiar, tarjetas de totales del conjunto filtrado, tabla ordenable en servidor, paginación y descarte de respuestas tardías. Reportes: **Compras**, **Ventas detalladas** (todas las páginas al exportar, 500 por página), **Ventas resumidas** (validación de fechas ≤ 366 días, filas por página), **Mejores clientes** (exporta la página visible, como la web).
  - **Análisis de ventas** (gráfico actual vs. anterior con detalle por punto, departamentos clicables, filtros rápidos y chips) y **Cartera de crédito** (por cliente / por factura, resumen global, filtro por cliente, imprimir página) + **Estado de cuenta** de crédito (también desde la pestaña Crédito de Clientes; exporta todo el período, máx. 5 000 movimientos).
  - Exportación: Excel `.xlsx` escrito sin dependencias pesadas (`archive`; `excel` choca con `pdf` por `xml`), guardado en Descargas y abierto; PDF con `pdf` (Segoe UI del sistema), abierto en el visor; Imprimir con el cuadro del sistema (`printing`).
  - Pendiente: el comprobante/ticket HTML (Ver transacción desde Análisis, Ver comprobante desde Estado de cuenta) — requiere el visor de tickets de la Fase 5b; importar/plantilla Excel del Inventario físico.
- [ ] Fase 8 – Pulido y comparación pantalla por pantalla; instalador
  - [x] Visor de tickets (`TicketDialog`, HTML del comprobante) enlazado desde Clientes (histórico/facturas pendientes), Movimientos de Artículos (ventas/devoluciones; inventario físico abre la hoja), Análisis de ventas y Estado de cuenta.
  - [x] Inventario físico: plantilla Excel e importación de conteos (lector `.xlsx` propio, validación como la web, resolución de líneas en el servidor).
  - [x] Panel de Notificaciones (botón de la subnav y tarjetas del Dashboard): pestañas Reposición, Compras pendientes de recibir, Cotizaciones y Pedidos web (nuevos / por vencer) con búsqueda, proveedor y umbral de días/horas, paginación y actualización. Desde Reposición se abre el artículo; desde Compras se ve o se recibe la orden (renueva los contadores). Cotizaciones y pedidos web son solo consulta (se atienden en el POS).
  - Descartado: subida de imágenes en Artículos (decisión del usuario); visor de OC desde Movimientos (la web tampoco lo enlaza: solo muestra el número); ícono del administrador (ya lo puso el usuario).
  - Pendiente: revisión visual contra la web con la app corriendo e instalador (solo cuando el usuario lo decida).

## Pendiente conocido
- Icono propio del Administrador (hoy usa el mismo del POS).
