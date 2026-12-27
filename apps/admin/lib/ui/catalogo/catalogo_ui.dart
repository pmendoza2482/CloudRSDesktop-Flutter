import 'package:cloudrs_core/auth/auth_controller.dart';
import 'package:cloudrs_core/network/api_exception.dart';
import 'package:cloudrs_core/seguridad/panel_permiso_dialog.dart';
import 'package:cloudrs_core/theme/app_theme.dart';
import 'package:cloudrs_core/ui/avisos_host.dart';
import 'package:cloudrs_core/ui/dialogo.dart';
import 'package:cloudrs_core/ui/notificaciones.dart';
import 'package:cloudrs_core/ui/permiso_seguridad.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../../features/shell/shell_state.dart';

/// Quién modifica el registro: nombre completo del usuario, o su login (`getModificadoPor`).
String modificadoPorActual(WidgetRef ref) {
  final u = ref.read(authControllerProvider).usuario;
  final nombre = u?.nombreCompleto.trim() ?? '';
  if (nombre.isNotEmpty) return nombre;
  return (u?.login.isNotEmpty ?? false) ? u!.login : 'Desconocido';
}

/// Recorta a [max] caracteres tras quitar espacios (`sanitize` de la web).
String recortar(String? v, int max) {
  final t = (v ?? '').trim();
  return t.length > max ? t.substring(0, max) : t;
}

/// Botón de barra de herramientas (`btn btn-outline-secondary border-0 btn-sm`).
/// En modo seguridad queda marcado en rojo y el clic derecho abre el panel de niveles de
/// [permiso]; el clic izquierdo no ejecuta la acción.
class BotonBarra extends ConsumerWidget {
  const BotonBarra({
    super.key,
    required this.icono,
    required this.texto,
    required this.colorIcono,
    required this.onPressed,
    this.permiso,
    this.tituloPermiso,
    this.tooltip,
  });

  final FaIconData icono;
  final String texto;
  final Color colorIcono;

  /// `null` = deshabilitado (salvo en modo seguridad, donde siempre es configurable).
  final VoidCallback? onPressed;

  /// `null` = el botón no es configurable con el modo seguridad.
  final String? permiso, tituloPermiso;
  final String? tooltip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modo = ref.watch(modoSeguridadProvider);
    final habilitado = (modo && permiso != null) || onPressed != null;
    final boton = Tooltip(
      message: tooltip ?? texto,
      child: TextButton.icon(
        onPressed: habilitado ? (onPressed ?? () {}) : null,
        icon: FaIcon(
          icono,
          size: 13,
          color: habilitado ? colorIcono : colorIcono.withValues(alpha: .4),
        ),
        label: Text(
          texto,
          style: TextStyle(
            fontSize: 13,
            color: habilitado ? Tk.texto : Tk.textoSuave,
          ),
        ),
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          minimumSize: const Size(0, 30),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
    );
    return PermisoSeguridad(
      activo: modo && permiso != null,
      onConfigurar: () => mostrarPanelNiveles(
        context,
        ref,
        codigo: permiso!,
        titulo: tituloPermiso ?? texto,
        alPerderPermiso: ref.read(modoSeguridadProvider.notifier).cerrar,
      ),
      child: boton,
    );
  }
}

/// Separador vertical de la barra (`.subnav__sep`).
class SepBarra extends StatelessWidget {
  const SepBarra({super.key});
  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 18,
    margin: const EdgeInsets.symmetric(horizontal: 6),
    color: Tk.borde,
  );
}

/// Texto con asterisco rojo para los campos obligatorios.
class EtiquetaCampo extends StatelessWidget {
  const EtiquetaCampo(this.texto, {super.key, this.requerido = false});
  final String texto;
  final bool requerido;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(text: texto),
          if (requerido)
            const TextSpan(
              text: ' *',
              style: TextStyle(color: Tk.peligro),
            ),
        ],
        style: const TextStyle(fontSize: 14, color: Tk.texto),
      ),
    ),
  );
}

/// Campo de texto con etiqueta, límite de longitud y aviso "Máximo N caracteres".
class CampoTexto extends StatefulWidget {
  const CampoTexto({
    super.key,
    required this.etiqueta,
    required this.controller,
    this.requerido = false,
    this.maxLength,
    this.numerico = false,
    this.decimal = false,
    this.lineas = 1,
    this.soloLectura = false,
    this.oculto = false,
    this.sufijo,
    this.hint,
    this.onEnviar,
  });

  final String etiqueta;
  final ValueChanged<String>? onEnviar;
  final TextEditingController controller;
  final bool requerido, numerico, decimal, soloLectura, oculto;
  final int? maxLength;
  final int lineas;
  final Widget? sufijo;
  final String? hint;

  @override
  State<CampoTexto> createState() => _CampoTextoState();
}

class _CampoTextoState extends State<CampoTexto> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_cambio);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_cambio);
    super.dispose();
  }

  void _cambio() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final max = widget.maxLength;
    final lleno = max != null && widget.controller.text.length >= max;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        EtiquetaCampo(widget.etiqueta, requerido: widget.requerido),
        TextField(
          controller: widget.controller,
          readOnly: widget.soloLectura,
          onSubmitted: widget.onEnviar,
          obscureText: widget.oculto,
          maxLength: max,
          maxLines: widget.lineas,
          minLines: widget.lineas,
          keyboardType: widget.numerico
              ? TextInputType.numberWithOptions(
                  decimal: widget.decimal,
                  signed: widget.decimal,
                )
              : null,
          decoration: InputDecoration(
            isDense: true,
            counterText: '',
            hintText: widget.hint,
            suffixIcon: widget.sufijo,
            filled: widget.soloLectura,
            fillColor: widget.soloLectura ? const Color(0xFFF1F3F6) : null,
          ),
        ),
        if (lleno)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                'Máximo $max caracteres',
                style: const TextStyle(fontSize: 12, color: Tk.peligro),
              ),
            ),
          ),
      ],
    );
  }
}

/// Encabezado de sección de un formulario ("General", "Visibilidad"…).
class SeccionForm extends StatelessWidget {
  const SeccionForm(this.titulo, {super.key, required this.child});
  final String titulo;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        titulo,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
      const Divider(height: 14, color: Tk.bordeSuave),
      const SizedBox(height: 6),
      child,
    ],
  );
}

/// Modal estándar de los catálogos: título, contenido y botones Cancelar / Guardar.
class ModalCatalogo extends StatelessWidget {
  const ModalCatalogo({
    super.key,
    required this.titulo,
    required this.child,
    required this.guardarTexto,
    required this.onGuardar,
    this.guardando = false,
    this.ancho = 720,
    this.soloCerrar = false,
    this.resultadoAlCerrar,
  });

  final String titulo, guardarTexto;
  final Widget child;
  final VoidCallback onGuardar;
  final bool guardando, soloCerrar;
  final double ancho;

  /// Resultado que devuelve el modal al cerrarse sin guardar (p. ej. si ya hubo cambios).
  final bool Function()? resultadoAlCerrar;

  @override
  Widget build(BuildContext context) => AppDialog(
    titulo: titulo,
    ancho: ancho,
    onCerrar: () =>
        Navigator.of(context).pop(resultadoAlCerrar?.call() ?? false),
    footer: Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        BtnSecundario(
          soloCerrar ? 'Cerrar' : 'Cancelar',
          onPressed: guardando
              ? null
              : () =>
                    Navigator.of(context)
                        .pop(resultadoAlCerrar?.call() ?? false),
        ),
        if (!soloCerrar) ...[
          const SizedBox(width: 8),
          FilledButton(
            onPressed: guardando ? null : onGuardar,
            child: Text(guardando ? 'Guardando...' : guardarTexto),
          ),
        ],
      ],
    ),
    child: child,
  );
}

/// Valida → confirma → ejecuta [accion] → avisa. Devuelve `true` si se guardó.
/// [accion] devuelve el mensaje de éxito; un [ApiException] se muestra como error.
Future<bool> confirmarYGuardar(
  BuildContext context,
  WidgetRef ref, {
  required String titulo,
  required String mensaje,
  required String confirmar,
  required Future<String> Function() accion,
  void Function(bool guardando)? alCambiar,
}) async {
  final ok = await confirmarDialogo(
    context,
    titulo: titulo,
    mensaje: mensaje,
    confirmar: confirmar,
  );
  if (!ok) return false;
  final aviso = ref.read(avisoProvider.notifier);
  alCambiar?.call(true);
  try {
    aviso.exito(await accion());
    return true;
  } on ApiException catch (e) {
    aviso.error(e.message);
    return false;
  } finally {
    alCambiar?.call(false);
  }
}

/// Abre un modal de formulario; `true` = se guardó y hay que recargar.
Future<bool> abrirModal(BuildContext context, Widget dialogo) async =>
    (await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => dialogo,
    )) ??
    false;

/// Campo de fecha (`yyyy-MM-dd` en el controlador) con selector de calendario.
class CampoFecha extends StatelessWidget {
  const CampoFecha({
    super.key,
    required this.etiqueta,
    required this.controller,
  });
  final String etiqueta;
  final TextEditingController controller;

  Future<void> _elegir(BuildContext context) async {
    final actual = DateTime.tryParse(controller.text);
    final f = await showDatePicker(
      context: context,
      initialDate: actual ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
    );
    if (f != null) {
      controller.text =
          '${f.year.toString().padLeft(4, '0')}-${f.month.toString().padLeft(2, '0')}-${f.day.toString().padLeft(2, '0')}';
    }
  }

  @override
  Widget build(BuildContext context) => CampoTexto(
    etiqueta: etiqueta,
    controller: controller,
    hint: 'aaaa-mm-dd',
    maxLength: 10,
    sufijo: IconButton(
      tooltip: 'Elegir fecha',
      icon: const FaIcon(FontAwesomeIcons.calendarDays, size: 14),
      onPressed: () => _elegir(context),
    ),
  );
}

/// Pestañas de un modal. Solo se construye la pestaña activa (las que consultan datos los
/// cargan al mostrarse, como la web); el estado del formulario vive en el modal.
class PestanasForm extends StatefulWidget {
  const PestanasForm({
    super.key,
    required this.etiquetas,
    required this.cuerpo,
    this.alCambiar,
    this.indiceInicial = 0,
  });
  final List<String> etiquetas;
  final Widget Function(int indice) cuerpo;
  final ValueChanged<int>? alCambiar;
  final int indiceInicial;

  @override
  State<PestanasForm> createState() => PestanasFormState();
}

class PestanasFormState extends State<PestanasForm> {
  late int _i = widget.indiceInicial;

  /// Cambia de pestaña; [notificar] false no dispara `alCambiar` (saltos programáticos).
  void ir(int i, {bool notificar = true}) {
    setState(() => _i = i);
    if (notificar) widget.alCambiar?.call(i);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Tk.bordeSuave)),
        ),
        child: Row(
          children: [
            for (var k = 0; k < widget.etiquetas.length; k++)
              InkWell(
                onTap: () => ir(k),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: k == _i ? Tk.primario : Colors.transparent,
                        width: 2,
                      ),
                    ),
                  ),
                  child: Text(
                    widget.etiquetas[k],
                    style: TextStyle(
                      fontWeight: FontWeight.w500,
                      color: k == _i ? Tk.primario : Tk.textoMedio,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      widget.cuerpo(_i),
    ],
  );
}

/// Alerta (error / advertencia / info) con texto multilínea y acción opcional.
class AlertaCat extends StatelessWidget {
  const AlertaCat(
    this.texto, {
    super.key,
    this.tipo = 'error',
    this.accion,
    this.textoAccion,
  });
  final String texto, tipo;
  final VoidCallback? accion;
  final String? textoAccion;

  @override
  Widget build(BuildContext context) {
    final (fondo, color) = switch (tipo) {
      'advertencia' => (const Color(0xFFFFF3CD), const Color(0xFF664D03)),
      'info' => (const Color(0xFFCFE2FF), const Color(0xFF052C65)),
      _ => (const Color(0xFFF8D7DA), const Color(0xFF842029)),
    };
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(texto, style: TextStyle(color: color)),
          ),
          if (accion != null)
            TextButton(
              onPressed: accion,
              child: Text(textoAccion ?? 'Reintentar'),
            ),
        ],
      ),
    );
  }
}

/// Campo de solo lectura (`form-control bg-light`).
class CampoLectura extends StatelessWidget {
  const CampoLectura(this.etiqueta, this.valor, {super.key});
  final String etiqueta, valor;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      EtiquetaCampo(etiqueta),
      TextFormField(
        key: ValueKey(valor),
        initialValue: valor,
        readOnly: true,
        decoration: const InputDecoration(
          isDense: true,
          filled: true,
          fillColor: Color(0xFFF1F3F6),
        ),
      ),
    ],
  );
}
