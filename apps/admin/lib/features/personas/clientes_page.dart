import 'package:cloudrs_core/auth/auth_controller.dart';
import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/dialogo.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/formato.dart';
import '../../data/personas_repository.dart';
import '../../ui/catalogo/catalogo_page.dart';
import '../../ui/catalogo/catalogo_ui.dart';
import '../../ui/catalogo/personalizados.dart';
import '../reportes/cartera_page.dart' show EstadoCuentaDialog;
import '../shell/permisos_admin.dart';
import '../tickets/ticket_dialog.dart';

const _max = (
  numeroCuenta: 25,
  nombres: 45,
  apellidos: 45,
  telefono: 20,
  correo: 45,
  direccion: 120,
  ciudad: 45,
  pais: 30,
  notas: 250,
);

/// `ClientesComponent`. Pendiente de la Fase 5b (viene de la web): ver factura de una venta,
/// cobrar/devolver desde el cliente (flujos del POS), anular abonos, devoluciones y estado de cuenta.
class ClientesPage extends ConsumerWidget {
  const ClientesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(personasRepositoryProvider);
    return CatalogoPage<ClienteItem>(
      titulo: 'Clientes',
      placeholderBusqueda: 'Número de cuenta, nombres, apellidos...',
      cargar: (p, f) => repo.clientes(pagina: p, filtro: f),
      idDe: (i) => i.id,
      columnas: [
        ColumnaCat.texto<ClienteItem>(
          'Número de cuenta',
          (i) => i.numeroCuenta,
        ),
        ColumnaCat.texto<ClienteItem>('Nombres', (i) => i.nombres, flex: 2),
        ColumnaCat.texto<ClienteItem>('Apellidos', (i) => i.apellidos, flex: 2),
        ColumnaCat.texto<ClienteItem>('Teléfono', (i) => i.telefono),
      ],
      textoNuevo: 'Nuevo cliente',
      textoPropiedades: 'Propiedades de cliente',
      textoEliminar: 'Eliminar cliente',
      permisoCrear: PermisosAdmin.clientesCrear,
      permisoEditar: PermisosAdmin.clientesEditar,
      permisoEliminar: PermisosAdmin.clientesEliminar,
      nuevo: (c) => abrirModal(c, const ClienteDialog()),
      editar: (c, i) async {
        try {
          final d = await repo.clientePorId(i.id);
          if (!c.mounted) return false;
          return await abrirModal(c, ClienteDialog(id: i.id, detalle: d));
        } on ApiException catch (e) {
          ref.read(avisoProvider.notifier).error(e.message);
          return false;
        }
      },
    );
  }
}

class ClienteDialog extends ConsumerStatefulWidget {
  const ClienteDialog({super.key, this.id, this.detalle});
  final int? id;
  final Map<String, dynamic>? detalle;

  @override
  ConsumerState<ClienteDialog> createState() => _ClienteDialogState();
}

class _ClienteDialogState extends ConsumerState<ClienteDialog> {
  final _pestanas = GlobalKey<PestanasFormState>();
  late final Map<String, dynamic> _d = widget.detalle ?? const {};
  String _t(String k) => (_d[k] ?? '').toString();
  late final _cuenta = TextEditingController(text: _t('numeroCuenta'));
  late final _nombres = TextEditingController(text: _t('nombres'));
  late final _apellidos = TextEditingController(text: _t('apellidos'));
  late final _tel = TextEditingController(text: _t('telefono'));
  late final _correo = TextEditingController(text: _t('correoElectronico'));
  late final _direccion = TextEditingController(text: _t('direccion'));
  late final _ciudad = TextEditingController(text: _t('ciudad'));
  late final _pais = TextEditingController(text: _t('pais'));
  late final _notas = TextEditingController(text: _t('notas'));
  late bool _empleado = _d['empleado'] == true;
  final _pers = PersonalizadosCtl();
  bool _guardando = false;

  // Crédito
  CreditoCliente? _credito;
  bool _creditoCargando = false, _creditoConflicto = false;
  String _creditoError = '', _creditoFormError = '';
  bool _habilitado = false;
  final _limite = TextEditingController(text: '0'),
      _dias = TextEditingController(text: '30');
  int _solicitudCredito = 0;

  bool get _editar => widget.id != null;
  AuthState get _auth => ref.read(authControllerProvider);
  bool get _puedeConsultar => _auth.tiene(PermisosAdmin.creditoConsultar);
  bool get _puedeConfigurar =>
      _puedeConsultar && _auth.tiene(PermisosAdmin.creditoConfigurar);

  @override
  void initState() {
    super.initState();
    _pers.cargar(_d);
  }

  @override
  void dispose() {
    for (final c in [
      _cuenta,
      _nombres,
      _apellidos,
      _tel,
      _correo,
      _direccion,
      _ciudad,
      _pais,
      _notas,
      _limite,
      _dias,
    ]) {
      c.dispose();
    }
    _pers.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------- crédito
  Future<void> _cargarCredito() async {
    if (!_editar || !_puedeConsultar) return;
    final n = ++_solicitudCredito;
    setState(() {
      _creditoCargando = true;
      _creditoError = '';
      _creditoConflicto = false;
    });
    try {
      final c = await ref.read(personasRepositoryProvider).credito(widget.id!);
      if (!mounted || n != _solicitudCredito) return;
      setState(() {
        _credito = c;
        _habilitado = c.habilitado;
        _limite.text = '${c.limite}';
        _dias.text = '${c.dias}';
      });
    } on ApiException catch (e) {
      if (mounted && n == _solicitudCredito) {
        setState(() => _creditoError = e.message);
      }
    } finally {
      if (mounted && n == _solicitudCredito) {
        setState(() => _creditoCargando = false);
      }
    }
  }

  String _validarCredito() {
    final limite = double.tryParse(_limite.text.trim());
    final dias = int.tryParse(_dias.text.trim());
    if (limite == null || limite < 0) {
      return 'El límite de crédito debe ser un monto mayor o igual a cero.';
    }
    if (limite > 9999999999999999.99 ||
        double.parse(limite.toStringAsFixed(2)) != limite) {
      return 'El límite de crédito admite hasta dos decimales y el máximo permitido por el sistema.';
    }
    if (_habilitado && limite <= 0) {
      return 'Para habilitar el crédito, el límite debe ser mayor que cero.';
    }
    if (dias == null || dias < 1 || dias > 3650) {
      return 'El plazo debe ser un número entero entre 1 y 3650 días.';
    }
    return '';
  }

  // ------------------------------------------------------------- guardar
  Future<void> _guardar() async {
    final incluirCredito = _editar
        ? (_credito != null && _puedeConfigurar)
        : _puedeConfigurar;
    if (incluirCredito) {
      final e = _validarCredito();
      if (e.isNotEmpty) {
        setState(() => _creditoFormError = e);
        _pestanas.currentState?.ir(3, notificar: false);
        return;
      }
    }
    final dto = <String, dynamic>{
      'numeroCuenta': recortar(_cuenta.text, _max.numeroCuenta),
      'nombres': recortar(_nombres.text, _max.nombres),
      'apellidos': recortar(_apellidos.text, _max.apellidos),
      'empleado': _empleado,
      'telefono': recortar(_tel.text, _max.telefono),
      'correoElectronico': recortar(_correo.text, _max.correo),
      'direccion': recortar(_direccion.text, _max.direccion),
      'ciudad': recortar(_ciudad.text, _max.ciudad),
      'pais': recortar(_pais.text, _max.pais),
      'notas': recortar(_notas.text, _max.notas),
      'modificadoPor': recortar(modificadoPorActual(ref), 91),
      ..._pers.toJson(),
      if (incluirCredito) ...{
        'creditoHabilitado': _habilitado,
        'limiteCredito': double.parse(_limite.text.trim()),
        'diasCredito': int.parse(_dias.text.trim()),
        if (_editar) 'creditoVersion': _credito!.version,
      },
    };
    final repo = ref.read(personasRepositoryProvider);
    final ok = await confirmarYGuardar(
      context,
      ref,
      titulo: _editar ? 'Actualizar cliente' : 'Crear cliente',
      mensaje:
          'Vas a ${_editar ? 'actualizar el cliente seleccionado' : 'crear un nuevo cliente'}, ¿Deseas continuar?',
      confirmar: _editar ? 'Actualizar' : 'Guardar',
      alCambiar: (g) => mounted ? setState(() => _guardando = g) : null,
      accion: () async {
        try {
          return _editar
              ? await repo.actualizarCliente(widget.id!, dto)
              : await repo.crearCliente(dto);
        } on ApiException catch (e) {
          // Otro usuario cambió el crédito (versión): se avisa en la pestaña Crédito.
          if (e.statusCode == 409 && _credito != null && mounted) {
            setState(() {
              _creditoConflicto = true;
              _creditoError = 'Otro usuario modificó la configuración de crédito. Recarga los datos y revisa antes de guardar de nuevo.';
            });
            _pestanas.currentState?.ir(3, notificar: false);
          }
          rethrow;
        }
      },
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  // ---------------------------------------------------------------- UI
  Widget _fila(List<Widget> hijos) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < hijos.length; i++) ...[
          if (i > 0) const SizedBox(width: 12),
          Expanded(child: hijos[i]),
        ],
      ],
    ),
  );

  Widget _soloLectura(String etiqueta, String valor) =>
      CampoLectura(etiqueta, valor);

  Widget _general() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SeccionForm(
        'General',
        child: Column(
          children: [
            _fila([
              CampoTexto(
                etiqueta: 'Número de cuenta',
                controller: _cuenta,
                maxLength: _max.numeroCuenta,
              ),
              Padding(
                padding: const EdgeInsets.only(top: 22),
                child: CasillaForm(
                  'Empleado',
                  valor: _empleado,
                  onCambio: (v) => setState(() => _empleado = v),
                ),
              ),
              const SizedBox.shrink(),
            ]),
            _fila([
              CampoTexto(
                etiqueta: 'Nombres',
                controller: _nombres,
                maxLength: _max.nombres,
              ),
              CampoTexto(
                etiqueta: 'Apellidos',
                controller: _apellidos,
                maxLength: _max.apellidos,
              ),
            ]),
            _fila([
              CampoTexto(
                etiqueta: 'Teléfono',
                controller: _tel,
                maxLength: _max.telefono,
              ),
              CampoTexto(
                etiqueta: 'Correo electrónico',
                controller: _correo,
                maxLength: _max.correo,
              ),
            ]),
            _fila([
              CampoTexto(
                etiqueta: 'Dirección',
                controller: _direccion,
                maxLength: _max.direccion,
              ),
            ]),
            _fila([
              CampoTexto(
                etiqueta: 'Ciudad',
                controller: _ciudad,
                maxLength: _max.ciudad,
              ),
              CampoTexto(
                etiqueta: 'País',
                controller: _pais,
                maxLength: _max.pais,
              ),
            ]),
            _fila([
              CampoTexto(
                etiqueta: 'Notas',
                controller: _notas,
                maxLength: _max.notas,
                lineas: 3,
              ),
            ]),
          ],
        ),
      ),
      const SizedBox(height: 8),
      SeccionForm(
        'Totales',
        child: _fila([
          _soloLectura(
            'Ventas totales',
            dineroL(((_d['ventasTotales'] as num?) ?? 0)),
          ),
          _soloLectura('Última compra', fechaHoraHn(_d['ultimaCompra'])),
          _soloLectura(
            'Compras totales',
            '${(_d['comprasTotales'] as num?) ?? 0}',
          ),
          _soloLectura(
            'Total ahorros',
            dineroL(((_d['totalAhorros'] as num?) ?? 0)),
          ),
        ]),
      ),
    ],
  );

  Widget _formCredito() => Wrap(
    spacing: 12,
    runSpacing: 12,
    crossAxisAlignment: WrapCrossAlignment.end,
    children: [
      SizedBox(
        width: 200,
        child: CasillaForm(
          'Crédito habilitado',
          valor: _habilitado,
          onCambio: _puedeConfigurar
              ? (v) => setState(() => _habilitado = v)
              : null,
        ),
      ),
      SizedBox(
        width: 200,
        child: CampoTexto(
          etiqueta: 'Límite de crédito',
          controller: _limite,
          numerico: true,
          decimal: true,
          soloLectura: !_puedeConfigurar,
        ),
      ),
      SizedBox(
        width: 160,
        child: CampoTexto(
          etiqueta: 'Plazo (días)',
          controller: _dias,
          numerico: true,
          soloLectura: !_puedeConfigurar,
        ),
      ),
    ],
  );

  Widget _credito_() {
    if (!_editar) {
      if (!_puedeConfigurar) {
        return const Padding(
          padding: EdgeInsets.all(12),
          child: Center(
            child: Text(
              'El cliente se creará sin configuración de crédito; no tienes permiso para configurarla.',
              style: TextStyle(color: Tk.textoSuave),
            ),
          ),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _formCredito(),
          const SizedBox(height: 6),
          const Text(
            'El crédito se configura junto con el cliente usando el botón Guardar.',
            style: TextStyle(fontSize: 12, color: Tk.textoSuave),
          ),
          if (_creditoFormError.isNotEmpty) AlertaCat(_creditoFormError),
        ],
      );
    }
    if (!_puedeConsultar) {
      return const AlertaCat(
        'No tienes permiso para consultar el crédito de este cliente.',
        tipo: 'advertencia',
      );
    }
    final c = _credito;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_auth.tiene(PermisosAdmin.creditoReportes))
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) => EstadoCuentaDialog(clienteId: widget.id!),
                ),
                child: const Text('Estado de cuenta'),
              ),
            ),
          ),
        const AlertaCat(
          'Las ventas y los abonos a crédito están disponibles en el POS según el catálogo de formas de pago y los permisos asignados.',
          tipo: 'info',
        ),
        if (_creditoConflicto)
          AlertaCat(
            _creditoError,
            tipo: 'advertencia',
            accion: _cargarCredito,
            textoAccion: 'Recargar',
          ),
        if (_creditoError.isNotEmpty && !_creditoConflicto)
          AlertaCat(_creditoError, accion: _cargarCredito),
        if (_creditoCargando)
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text(
              'Cargando crédito...',
              style: TextStyle(color: Tk.textoSuave),
            ),
          ),
        if (!_creditoCargando && c != null) ...[
          _fila([
            _soloLectura(
              'Estado',
              c.habilitado ? 'Habilitado' : 'Deshabilitado',
            ),
            _soloLectura('Balance pendiente', dineroL(c.balance)),
            _soloLectura('Límite de crédito', dineroL(c.limite)),
            _soloLectura('Disponible', dineroL(c.disponible)),
          ]),
          _formCredito(),
          if (_puedeConfigurar)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Los cambios de crédito se guardan junto con el cliente usando el botón Actualizar.',
                style: TextStyle(fontSize: 12, color: Tk.textoSuave),
              ),
            ),
          if (_creditoFormError.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: AlertaCat(_creditoFormError),
            ),
          const SizedBox(height: 14),
          _ListaCredito(clienteId: widget.id!),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final etiquetas =
        ref.watch(etiquetasPersonalizadasProvider('C')).value ??
        const <String, String>{};
    return ModalCatalogo(
      titulo: _editar ? 'Propiedades del cliente' : 'Nuevo cliente',
      guardarTexto: _editar ? 'Actualizar' : 'Guardar',
      guardando: _guardando,
      onGuardar: _guardar,
      ancho: 960,
      child: PestanasForm(
        key: _pestanas,
        etiquetas: const ['General', 'Histórico', 'Adicional', 'Crédito'],
        alCambiar: (i) {
          if (i == 3 && _editar) _cargarCredito();
        },
        cuerpo: (i) => switch (i) {
          1 =>
            _editar
                ? HistoricoVentasTab(clienteId: widget.id!)
                : const Padding(
                    padding: EdgeInsets.all(12),
                    child: Center(
                      child: Text(
                        'No hay datos históricos disponibles.',
                        style: TextStyle(color: Tk.textoSuave),
                      ),
                    ),
                  ),
          2 => PersonalizadosTab(ctl: _pers, etiquetas: etiquetas),
          3 => _credito_(),
          _ => _general(),
        },
      ),
    );
  }
}

/// Tabla paginada sencilla que se carga al mostrarse (histórico, pendientes, abonos).
class _TablaPaginada<T> extends StatefulWidget {
  const _TablaPaginada({
    super.key,
    required this.cargar,
    required this.encabezados,
    required this.celdas,
    required this.vacio,
    this.titulo,
  });
  final Future<Pagina<T>> Function(int pagina) cargar;
  final List<(String, int, bool)>
  encabezados; // título, flex, alineado a la derecha
  final List<Widget> Function(BuildContext context, T item) celdas;
  final String vacio;
  final String? titulo;

  @override
  State<_TablaPaginada<T>> createState() => _TablaPaginadaState<T>();
}

class _TablaPaginadaState<T> extends State<_TablaPaginada<T>> {
  List<T> _items = [];
  int _pagina = 1, _paginas = 1;
  bool _cargando = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _ir(1);
  }

  Future<void> _ir(int pagina) async {
    setState(() {
      _cargando = true;
      _error = '';
    });
    try {
      final p = await widget.cargar(pagina);
      if (!mounted) return;
      setState(() {
        _items = p.items;
        _pagina = p.paginaActual;
        _paginas = p.totalPaginas < 1 ? 1 : p.totalPaginas;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _items = [];
        _paginas = 1;
      });
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.titulo != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              widget.titulo!,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        if (_error.isNotEmpty) AlertaCat(_error, accion: () => _ir(_pagina)),
        if (_cargando)
          const Padding(
            padding: EdgeInsets.only(bottom: 6),
            child: Text('Cargando...', style: TextStyle(color: Tk.textoSuave)),
          ),
        Container(
          decoration: BoxDecoration(border: Border.all(color: Tk.bordeSuave)),
          child: Column(
            children: [
              Container(
                color: const Color(0xFFF1F3F6),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    for (final h in widget.encabezados)
                      Expanded(
                        flex: h.$2,
                        child: Text(
                          h.$1,
                          textAlign: h.$3 ? TextAlign.right : TextAlign.left,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                  ],
                ),
              ),
              if (_items.isEmpty && !_cargando && _error.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(18),
                  child: Text(
                    widget.vacio,
                    style: const TextStyle(color: Tk.textoSuave),
                  ),
                )
              else
                for (var i = 0; i < _items.length; i++)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: i.isOdd ? Tk.filaPar : Colors.white,
                      border: const Border(
                        top: BorderSide(color: Tk.bordeSuave),
                      ),
                    ),
                    child: Row(children: widget.celdas(context, _items[i])),
                  ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(
              'Página $_pagina de $_paginas',
              style: const TextStyle(fontSize: 13, color: Tk.textoSuave),
            ),
            const Spacer(),
            BtnSecundario(
              'Anterior',
              onPressed: _pagina <= 1 || _cargando
                  ? null
                  : () => _ir(_pagina - 1),
            ),
            const SizedBox(width: 6),
            BtnSecundario(
              'Siguiente',
              onPressed: _pagina >= _paginas || _cargando
                  ? null
                  : () => _ir(_pagina + 1),
            ),
          ],
        ),
      ],
    );
  }
}

/// Número de transacción que abre su ticket.
Widget _tx(BuildContext context, int? id, {int flex = 1}) => Expanded(
  flex: flex,
  child: id == null || id <= 0
      ? const Text('')
      : Align(
          alignment: Alignment.centerLeft,
          child: InkWell(
            onTap: () => TicketDialog.mostrarTransaccion(context, id),
            child: Text(
              '$id',
              style: const TextStyle(
                color: Tk.primario,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        ),
);

Widget _c(String t, {int flex = 1, bool derecha = false}) => Expanded(
  flex: flex,
  child: Text(
    t,
    textAlign: derecha ? TextAlign.right : TextAlign.left,
    overflow: TextOverflow.ellipsis,
  ),
);

/// Pestaña "Histórico": artículos vendidos al cliente.
class HistoricoVentasTab extends ConsumerWidget {
  const HistoricoVentasTab({super.key, required this.clienteId});
  final int clienteId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(personasRepositoryProvider);
    return _TablaPaginada<VentaCliente>(
      cargar: (p) => repo.ventasDeCliente(clienteId, pagina: p),
      vacio: 'Sin ventas registradas',
      encabezados: const [
        ('Fecha', 2, false),
        ('Transacción', 1, false),
        ('Código', 1, false),
        ('Descripción', 3, false),
        ('Precio', 1, true),
        ('Cantidad', 1, true),
      ],
      celdas: (context, v) => [
        _c(fechaHoraPlana(v.fecha), flex: 2),
        _tx(context, v.transaccionId),
        _c(v.codigo),
        _c(v.descripcion, flex: 3),
        _c(dineroL(v.precio), derecha: true),
        _c(numeroFmt(v.cantidad), derecha: true),
      ],
    );
  }
}

/// Facturas pendientes y abonos del cliente (solo consulta).
class _ListaCredito extends ConsumerWidget {
  const _ListaCredito({required this.clienteId});
  final int clienteId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(personasRepositoryProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _TablaPaginada<CuentaPendiente>(
          titulo: 'Facturas pendientes',
          cargar: (p) => repo.pendientes(clienteId, pagina: p),
          vacio: 'Este cliente no tiene facturas pendientes',
          encabezados: const [
            ('Transacción', 1, false),
            ('Vencimiento', 1, false),
            ('Importe original', 1, true),
            ('Saldo pendiente', 1, true),
          ],
          celdas: (context, p) => [
            _tx(context, p.transaccionId),
            _c(soloFecha(p.vencimiento)),
            _c(dineroL(p.importe), derecha: true),
            _c(dineroL(p.saldo), derecha: true),
          ],
        ),
        const SizedBox(height: 16),
        _TablaPaginada<CobroItem>(
          titulo: 'Abonos',
          cargar: (p) => repo.cobros(clienteId, pagina: p),
          vacio: 'Este cliente no tiene abonos registrados',
          encabezados: const [
            ('Cobro', 1, false),
            ('Fecha', 2, false),
            ('Monto aplicado', 1, true),
            ('Estado', 1, false),
          ],
          celdas: (context, c) => [
            _c('${c.id}'),
            _c(fechaHoraHn(c.fecha?.toIso8601String()), flex: 2),
            _c(dineroL(c.total), derecha: true),
            Expanded(
              child: c.estado == 'Anulado'
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: Tk.peligro,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          'Anulado',
                          style: TextStyle(color: Colors.white, fontSize: 12),
                        ),
                      ),
                    )
                  : Text(c.estado),
            ),
          ],
        ),
      ],
    );
  }
}
