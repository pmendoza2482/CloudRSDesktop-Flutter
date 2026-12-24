# Migración del POS (BitTrack Angular → Flutter desktop)

Origen: `BitTrack-angular/src/app/pages/pos` (pos.component.ts 6 332 líneas + html 2 622 + scss 576).
Destino: Flutter Windows. Misma API, mismo comportamiento y misma apariencia.

## Decisiones

| Tema | Decisión | Motivo |
|---|---|---|
| Nº de caja y URL del backend | JSON en `%PROGRAMDATA%\CloudRS\POS\config.json` (respaldo: `%LOCALAPPDATA%`), escritura atómica | Pertenecen a la **PC**, no al usuario de Windows: varios usuarios de una misma caja comparten la configuración; N cajas = N PCs con su propio número. |
| Tokens | Solo en memoria | Un POS compartido no debe persistir credenciales. Se pide login al abrir la app. |
| Solicitudes idempotentes (venta/cobro/devolución pendientes) | Archivo local en la misma carpeta de config (Fase 2) | Reemplaza `localStorage`; debe sobrevivir a un cierre de la app. |
| Impresión | Impresión silenciosa nativa (paquete `printing`), sin agente local | Pedido del cliente. El ticket HTML sigue viniendo de `Diario/*` (Fase 2). |
| Estado | Riverpod (`Notifier`), un controlador por área | Evita replicar el componente monolítico. |
| Cotizaciones y Pedidos Web | Fases 6 y 7 (al final) | Son módulos grandes y autónomos (Cotizaciones es un componente embebido de ~450 líneas + PDF); la venta y la caja son el núcleo diario. |

## Reglas de negocio que no se pueden reinterpretar
1. Montos **unitarios redondeados a 2 decimales antes** de multiplicar por la cantidad (`PosCalculator`, con pruebas).
2. Venta idempotente: `solicitudId` (UUID) + cuerpo congelado; reintento con el mismo cuerpo; consulta `GET transaccion/solicitudes/{id}`.
3. Venta ordinaria **no** envía `cotizacionId`; `idRecuperacion` es solo de devoluciones.
4. Escrituras (POST/PUT/DELETE) **nunca** se reintentan automáticamente tras un 401 (ya implementado en `ApiClient`).
5. Cada control depende de un código de permiso (`mis-permisos`); F9 Bloquear no requiere permiso.

## Fases
- [x] **Fase 0/1 – Base**: tema, config de instalación (URL + caja), login, `ApiClient` con renovación de sesión, permisos, layout principal, arranque (terminal → lote → config/impuestos), carrito (escaneo por código, cantidad, precio, quitar, limpiar), calculadora y totales.
- [x] **Fase 2 – Venta núcleo**: búsqueda de artículos y clientes (F2/F7), info de artículo y mensajes, captura de series, **Cobrar** (`GuardarVenta`), solicitud idempotente persistida en disco (consulta/reintento/bloqueo), transacción OK con series y garantías, flujo de impresión por modos 0/1/2.
  - **Pendiente de la fase**: la impresión física. El flujo y los avisos están hechos, pero `TicketPrinter` es un stub (`TicketPrinterPendiente`) hasta recibir una muestra real del `ticketHtml` y el tipo de impresora (ESC/POS vs. PDF).
  - Fuera de la fase, aunque el payload ya lo contempla: venta a crédito (F5), conversión de cotización (F6), recuperación/devolución (F4).
- [x] **Fase 3 – Caja**: Abrir/Cerrar lote y cantidades (con verificación previa al cierre), movimientos F10 (retiro/gasto/motivos → cobro → `GuardarDesembolso`), Visor de Diarios F4 (info, vista HTML, búsqueda por fechas), Bloquear F9 y reautenticación por sesión vencida (se conserva el carrito).
  - Desvíos deliberados respecto a la web: (1) el movimiento de caja es un estado explícito, no se deduce del título del encabezado (la web lo dejaba "pegado" al cancelar); (2) el campo *Motivo* es de solo lectura, se elige con la lupa (la web permitía teclear y luego fallaba); (3) al desbloquear se exige `pos.acceder` del usuario nuevo; (4) con sesión vencida el usuario queda fijo; (5) en el cierre, si el usuario ya ingresó una cantidad no se le vuelve a preguntar por ella.
  - Pendiente de impresión física: *Imprimir* y *Exportar PDF* del Diario dependen del `TicketPrinter` (necesita una muestra de `ticketHtml` y el tipo de impresora).
- [x] **Fase 4 – Recuperar / En espera / Devolución**: F12 alterna devolución (sin mezclar series); F11 recupera una transacción para devolverla (búsqueda por fechas paginada, líneas y cliente en negativo, `idRecuperacion` y referencia "Devolución de factura #N") o una factura en espera (listar, recuperar, descartar); "En espera" guarda el carrito con el mismo snapshot v1 que la web (intercambiable entre ambos clientes).
  - La confirmación de reemplazo del carrito se pide ANTES de llamar al endpoint destructivo de recuperar espera; si el payload no se puede interpretar, queda copia local en disco (reemplaza a `sessionStorage`) y se ofrece "Reintentar restauración".
  - Sigue bloqueada, igual que en la web, la devolución de artículos con series.
- [x] **Fase 5 – Crédito**: venta a crédito (botón en el modal de cobro, consulta de límite/disponible, un solo pago con el medio `esCredito`), **Pagar crédito** (cliente → facturas pendientes con abono por factura → previsualizar → medios de pago → `POST cobros-credito`) y **Devolver crédito** (venta → líneas/series/envío → previsualizar → medio de reintegro + motivo → `POST devoluciones-credito`).
  - Cobro y devolución usan el mismo motor idempotente que la venta (`SolicitudEngine`): UUID + cuerpo exacto persistidos en disco antes de enviar, consulta por solicitud, reintento del mismo cuerpo, bloqueo por `*_SOLICITUD_REUTILIZADA`, solo 400/409 descartan. Manejo de `COBRO_SALDO_CAMBIO`, `COBRO_MEDIO_NO_ADMITIDO`, `DEVOLUCION_SALDO_CAMBIO` y códigos de disponibilidad (recargan y vuelven a la selección).
  - Desvíos: (1) el resultado de un abono/devolución NO limpia el carrito en curso (la web lo hacía al cerrar el modal); (2) el cliente del abono se elige con el buscador de clientes estándar; (3) los pendientes de cobro/devolución se restauran desde disco al abrir el POS y se muestran en el panel derecho.
- [x] **Fase 6 – Cotizaciones**: **Guardar cotización** (borrador desde el carrito, solicitante/contacto/observaciones/vigencia 1–365 días; >7 exige `cotizaciones.condiciones`), **Cotizaciones** (listado con búsqueda/estado/paginación, detalle, actualizar disponibilidad, duplicar con precios actuales, eliminar línea sin inventario, anular con motivo, eliminar vencidas/anuladas) y **conversión cotización→venta**: "Cargar en POS" re-consulta el documento, valida el cálculo fiscal (`calculoPos`, `impuestoTotalPos`, totales) y monta el carrito con los importes históricos y el costo actual. Si el carrito sigue idéntico se vende con `cotizacionId` (cliente y totales del documento); si se edita, se marca "Modificada" y se vende como venta ordinaria. Códigos `COTIZACION_NO_VIGENTE/SIN_EXISTENCIA` (refrescan), `COTIZACION_VENTA_DIFERENTE` (conflicto), `COTIZACION_NO_ENCONTRADA`/403 (descarta la solicitud) y `CONFLICTO_CONCURRENCIA` (consulta por solicitud). *Pendiente*: botones Imprimir/PDF del documento (dependen del módulo de impresión).
- [x] **Fase 7 – Pedidos Web y Modo seguridad**:
  - **Pedidos Web (F8)**: listado con filtros (orden, cliente, teléfono, email, estado, fechas −15/+1 días) y paginación 20/50/100; detalle completo (datos, cliente, dirección, productos, totales, pagos, comprobante de transferencia con enlace externo); **Cambiar estado** con las mismas transiciones que la web; **Procesar venta** (`OrdenOnline/ProcesarVenta`): verifica si hay artículos serializados, recarga el pedido (debe seguir pendiente), captura una serie por unidad (validación contra series disponibles del pedido, sin repetir, máx. 1000), confirma por forma de pago y, en efectivo, pide el monto recibido (≥ total) y muestra el cambio. Visa: un resultado incierto (sin red/5xx) no reintenta, consulta el estado real del pedido.
  - **Modo seguridad** (escudo del encabezado, requiere `seguridad.administrar`): las acciones dejan de ejecutarse (atajos incluidos) y el **clic derecho** sobre cada control abre el panel de niveles 0‑5 de su permiso (`GET/PUT seguridad/permisos/{codigo}/niveles`), tras verificar que el código exista en el catálogo del módulo (`pos`, `Cotizaciones`, `Credito`). F5 ofrece elegir entre abrir/cerrar/generar Z. Un 403 o perder el permiso cierra el modo; al guardar se refrescan `mis-permisos`. Bloquear (F9) también sale del modo.
  - Desvíos: (1) no se usa el parámetro `?pedido=<id>` de las notificaciones (la app de escritorio no tiene notificaciones web); (2) el refresco de avisos tras procesar/cambiar estado se omite por la misma razón.

## Estructura
```
lib/
  core/        config (AppConfig, ConfigStore), network (Dio, sesión), theme, ui, utils
  features/
    setup/     configuración de instalación
    auth/      login, permisos
    pos/       domain (calculadora, líneas, permisos) · data (repositorio) ·
               application (controlador/estado) · presentation (widgets)
test/          calculadora (paridad con el POS web) y configuración
```

## Tema visual

La app usa el tema ERP "Modern Slate Enterprise" (`_erp-theme.scss` de BitTrack): tokens en `lib/core/theme/app_theme.dart` (`Tk`), cabecera/nav `#12263F`, primario `#1F4E8C`, cobrar en verde `#1E7B4F`, modo seguridad con borde rojo de 2px.

## Impresión

- Tickets (venta, recibos, Reporte Z): el backend envía `ticketHtml`; se compone con Flutter (`HtmlWidget`, Consolas), se rasteriza y se envía como PDF de rollo 80 mm a la impresora configurada en la terminal (`impresora1Nombre`, o la predeterminada de Windows) con `printing`. Funciona con térmicas y de oficina que tengan driver de Windows. Exportar PDF del Diario guarda en Descargas y abre.
- Cotizaciones: `cotizacion_pdf.dart` replica el documento web (Carta). "Imprimir" abre el diálogo de Windows; "PDF" guarda en Descargas y abre.
