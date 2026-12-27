import 'package:flutter/material.dart';

/// Tokens visuales del POS web (pos.component.scss + styles.scss), para paridad visual.
abstract final class Tk {
  // Tema ERP "Modern Slate Enterprise" (_erp-theme.scss del proyecto web).
  static const primario = Color(0xFF1F4E8C); // --erp-primary
  static const primarioHover = Color(0xFF183F73);
  static const primarioActivo = Color(0xFF12315A);
  static const primarioSutil = Color(0xFFE8EFF8); // --erp-primary-subtle
  static const primarioSutil2 = Color(0xFFD5E2F2);
  static const header = Color(0xFF12263F); // --erp-nav
  static const navHover = Color(0xFF1C3556);
  static const navTexto = Color(0xFFC9D5E6);
  static const navLinea = Color(0xFF35506F);
  static const fondo = Color(0xFFF3F5F8); // --erp-bg
  static const superficie2 = Color(0xFFF8FAFC);
  static const superficie3 = Color(0xFFEEF2F6);
  static const borde = Color(0xFFB9C4D2); // --erp-border-strong
  static const bordeSuave = Color(0xFFDDE3EB); // --erp-border
  static const texto = Color(0xFF1B2433);
  static const textoMedio = Color(0xFF475569);
  static const textoSuave = Color(0xFF667286);
  static const hint = Color(0xFF667286);
  static const acento = Color(0xFF1F4E8C); // importe total
  static const verde = Color(0xFF1E7B4F); // --erp-success
  static const verdeOscuro = Color(0xFF176A43);
  static const verdeSutil = Color(0xFFE6F4EC);
  static const peligro = Color(0xFFB42318); // --erp-danger
  static const bootstrapDanger = Color(0xFFB42318);
  static const peligroSutil = Color(0xFFFDECEA);
  static const ambar = Color(0xFFE0B24A);
  static const ambarOscuro = Color(0xFF9A6700); // --erp-warning
  static const ambarSutil = Color(0xFFFDF3DC);
  static const info = Color(0xFF1D6FB8);
  static const tablaHead = Color(0xFFEEF2F6); // --erp-surface-3
  static const filaPar = Color(0xFFF3F7FC);
  static const fuente = 'Segoe UI';

  static List<BoxShadow> get sombra1 => [
    BoxShadow(
      color: const Color(0xFF12263F).withValues(alpha: .06),
      blurRadius: 2,
      offset: const Offset(0, 1),
    ),
  ];
  static List<BoxShadow> get sombra3 => [
    BoxShadow(
      color: const Color(0xFF12263F).withValues(alpha: .22),
      blurRadius: 32,
      offset: const Offset(0, 12),
    ),
  ];
}

ThemeData construirTema() {
  final base = ColorScheme.fromSeed(
    seedColor: Tk.primario,
    primary: Tk.primario,
    error: Tk.peligro,
  );
  return ThemeData(
    dialogTheme: const DialogThemeData(barrierColor: Color(0x8012263F)),
    useMaterial3: true,
    colorScheme: base,
    fontFamily: Tk.fuente,
    scaffoldBackgroundColor: Tk.fondo,
    visualDensity: VisualDensity.compact,
    dividerColor: Tk.bordeSuave,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Tk.primario,
        foregroundColor: Colors.white,
        disabledBackgroundColor: Tk.superficie3,
        disabledForegroundColor: Tk.textoSuave,
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        minimumSize: const Size(0, 32),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Tk.primario,
        side: const BorderSide(color: Tk.primario),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        minimumSize: const Size(0, 32),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: Tk.primario),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Tk.primario : null,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: const BorderSide(color: Tk.borde),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: const BorderSide(color: Tk.borde),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: const BorderSide(color: Tk.primario, width: 1.5),
      ),
    ),
    textTheme: Typography.blackMountainView.apply(
      fontFamily: Tk.fuente,
      bodyColor: Tk.texto,
      displayColor: Tk.texto,
    ),
  );
}
