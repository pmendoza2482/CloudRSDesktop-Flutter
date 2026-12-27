import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'package:cloudrs_core/theme/app_theme.dart';

/// Barra de título propia (minimizar / maximizar / cerrar) con el color del header del POS.
class BarraTitulo extends StatefulWidget {
  const BarraTitulo({super.key, required this.titulo});
  final String titulo;

  @override
  State<BarraTitulo> createState() => _BarraTituloState();
}

class _BarraTituloState extends State<BarraTitulo> with WindowListener {
  bool _maximizada = true;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    // Garantiza el arranque maximizado aunque la ventana se haya mostrado antes de aplicarlo.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!await windowManager.isMaximized()) await windowManager.maximize();
      if (mounted) setState(() => _maximizada = true);
    });
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  @override
  void onWindowMaximize() => setState(() => _maximizada = true);

  @override
  void onWindowUnmaximize() => setState(() => _maximizada = false);

  Future<void> _alternar() async =>
      _maximizada ? windowManager.unmaximize() : windowManager.maximize();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 33,
      decoration: const BoxDecoration(
        color: Tk.header,
        border: Border(bottom: BorderSide(color: Color(0x26FFFFFF), width: 1)),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onDoubleTap: _alternar,
              child: DragToMoveArea(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: EdgeInsets.only(left: 12),
                    child: Text(
                      widget.titulo,
                      style: TextStyle(
                        color: Tk.navTexto,
                        fontSize: 12,
                        decoration: TextDecoration.none,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          _Boton(icono: Icons.remove, onTap: windowManager.minimize),
          _Boton(
            icono: _maximizada ? Icons.filter_none : Icons.crop_square,
            tamano: _maximizada ? 13 : 16,
            onTap: _alternar,
          ),
          _Boton(icono: Icons.close, cerrar: true, onTap: windowManager.close),
        ],
      ),
    );
  }
}

class _Boton extends StatefulWidget {
  const _Boton({
    required this.icono,
    required this.onTap,
    this.cerrar = false,
    this.tamano = 16,
  });
  final IconData icono;
  final VoidCallback onTap;
  final bool cerrar;
  final double tamano;

  @override
  State<_Boton> createState() => _BotonState();
}

class _BotonState extends State<_Boton> {
  bool _sobre = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _sobre = true),
      onExit: (_) => setState(() => _sobre = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          width: 46,
          height: 32,
          color: _sobre
              ? (widget.cerrar ? const Color(0xFFC42B1C) : Tk.navHover)
              : Colors.transparent,
          child: Icon(widget.icono, size: widget.tamano, color: Colors.white),
        ),
      ),
    );
  }
}
