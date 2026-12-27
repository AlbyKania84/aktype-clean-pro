import 'package:material_ui/material_ui.dart';

abstract final class Neon {
  static const ink = Color(0xFF04060C);
  static const surface = Color(0xFF0B101B);
  static const line = Color(0xFF26304A);
  static const text = Color(0xFFF3F7FF);
  static const textSoft = Color(0xFFC3CDE0);

  static const magenta = Color(0xFFFF2D88);
  static const orange = Color(0xFFFF7A2F);

  /// Teks peringatan kecil; lebih terang dari [orange] supaya terbaca.
  static const warning = Color(0xFFFF9A5C);
  static const violet = Color(0xFFB246FF);
  static const cyan = Color(0xFF1FF2D5);
  static const blue = Color(0xFF4A7DFF);

  static const display = 'Oxanium';

  static ThemeData theme() {
    const scheme = ColorScheme.dark(
      primary: cyan,
      onPrimary: ink,
      secondary: magenta,
      onSecondary: ink,
      error: orange,
      surface: ink,
      onSurface: text,
      onSurfaceVariant: textSoft,
      outline: line,
    );
    final base = ThemeData(
      colorScheme: scheme,
      scaffoldBackgroundColor: ink,
      fontFamily: 'Manrope',
    );
    return base.copyWith(
      textTheme: base.textTheme
          .copyWith(
            displayLarge: _display(64, FontWeight.w600, height: 1),
            headlineSmall: _display(24, FontWeight.w600),
            titleLarge: _display(20, FontWeight.w600),
            titleMedium: _display(17, FontWeight.w500),
            bodyLarge: const TextStyle(
              fontFamily: 'Manrope',
              fontSize: 16,
              fontWeight: FontWeight.w600,
              height: 1.35,
            ),
            bodyMedium: const TextStyle(
              fontFamily: 'Manrope',
              fontSize: 14,
              fontWeight: FontWeight.w500,
              height: 1.45,
              color: textSoft,
            ),
          )
          .apply(displayColor: text),
      appBarTheme: AppBarTheme(
        backgroundColor: ink,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: _display(20, FontWeight.w600).copyWith(color: text),
      ),
      checkboxTheme: CheckboxThemeData(
        side: const BorderSide(color: textSoft, width: 1.5),
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? magenta
              : Colors.transparent,
        ),
        checkColor: const WidgetStatePropertyAll(ink),
      ),
    );
  }

  static TextStyle _display(double size, FontWeight weight, {double? height}) =>
      TextStyle(
        fontFamily: display,
        fontSize: size,
        fontWeight: weight,
        height: height,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
}
