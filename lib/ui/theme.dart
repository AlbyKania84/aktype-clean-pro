import 'package:material_ui/material_ui.dart';

/// Semua warna aplikasi untuk satu tema. Tidak ada warna tetap di tempat lain.
class Palette {
  const Palette({
    required this.brightness,
    required this.ink,
    required this.surface,
    required this.line,
    required this.edge,
    required this.idle,
    required this.track,
    required this.text,
    required this.textSoft,
    required this.magenta,
    required this.orange,
    required this.warning,
    required this.violet,
    required this.cyan,
    required this.blue,
    required this.careful,
    required this.system,
    required this.downloads,
    required this.other,
    required this.hot,
    required this.flash,
    required this.failure,
  });

  final Brightness brightness;

  /// Latar layar, kartu, dan garis hiasnya.
  final Color ink;
  final Color surface;
  final Color line;

  /// Tepi kendali yang bisa ditekan, garis cincin yang belum menyala, dan alas bar.
  final Color edge;
  final Color idle;
  final Color track;
  final Color text;
  final Color textSoft;
  final Color magenta;
  final Color orange;

  /// Teks peringatan kecil; lebih terbaca dari [orange].
  final Color warning;
  final Color violet;
  final Color cyan;
  final Color blue;

  /// Tanda "hati-hati" dan bagian grafik penyimpanan.
  final Color careful;
  final Color system;
  final Color downloads;
  final Color other;

  /// Bagian animasi yang paling panas, dan warna kilatnya.
  final Color hot;
  final Color flash;

  /// Tulisan kesalahan di Terminal.
  final Color failure;

  static const dark = Palette(
    brightness: Brightness.dark,
    ink: Color(0xFF04060C),
    surface: Color(0xFF0B101B),
    line: Color(0xFF26304A),
    edge: Color(0xFF26304A),
    idle: Color(0xFF3C4E78),
    track: Color(0xFF1A2236),
    text: Color(0xFFF3F7FF),
    textSoft: Color(0xFFC3CDE0),
    magenta: Color(0xFFFF2D88),
    orange: Color(0xFFFF7A2F),
    warning: Color(0xFFFF9A5C),
    violet: Color(0xFFB246FF),
    cyan: Color(0xFF1FF2D5),
    blue: Color(0xFF4A7DFF),
    careful: Color(0xFFFFD23F),
    system: Color(0xFF6F7FA3),
    downloads: Color(0xFFD4F53C),
    other: Color(0xFFF3C9DC),
    hot: Color(0xFFF3F7FF),
    flash: Color(0xFFF3F7FF),
    failure: Color(0xFFFF8A8A),
  );

  /// Hitam murni sampai ke kartu, tanpa sapuan cahaya, supaya pikselnya mati.
  static const amoled = Palette(
    brightness: Brightness.dark,
    ink: Color(0xFF000000),
    surface: Color(0xFF000000),
    line: Color(0xFF3A486B),
    edge: Color(0xFF5F6F99),
    idle: Color(0xFF3C4E78),
    track: Color(0xFF1A2236),
    text: Color(0xFFF3F7FF),
    textSoft: Color(0xFFC3CDE0),
    magenta: Color(0xFFFF2D88),
    orange: Color(0xFFFF7A2F),
    warning: Color(0xFFFF9A5C),
    violet: Color(0xFFB246FF),
    cyan: Color(0xFF1FF2D5),
    blue: Color(0xFF4A7DFF),
    careful: Color(0xFFFFD23F),
    system: Color(0xFF6F7FA3),
    downloads: Color(0xFFD4F53C),
    other: Color(0xFFF3C9DC),
    hot: Color(0xFFF3F7FF),
    flash: Color(0xFFF3F7FF),
    failure: Color(0xFFFF8A8A),
  );

  /// Cahaya yang menambah terang tidak terlihat di latar putih, jadi warnanya
  /// lebih pekat dan kilatnya berwarna.
  static const light = Palette(
    brightness: Brightness.light,
    ink: Color(0xFFF4F7FC),
    surface: Color(0xFFFFFFFF),
    line: Color(0xFFD5DDEB),
    edge: Color(0xFF7C8AA8),
    idle: Color(0xFF7C8AA8),
    track: Color(0xFFD5DDEB),
    text: Color(0xFF0B1220),
    textSoft: Color(0xFF46536B),
    magenta: Color(0xFFC2185B),
    orange: Color(0xFFB34700),
    warning: Color(0xFFA03F00),
    violet: Color(0xFF7A2FC4),
    cyan: Color(0xFF007A6B),
    blue: Color(0xFF2F55D4),
    careful: Color(0xFF855D00),
    system: Color(0xFF6F7FA3),
    downloads: Color(0xFF5C7A00),
    other: Color(0xFF8D6E63),
    hot: Color(0xFF7A2FC4),
    flash: Color(0xFF007A6B),
    failure: Color(0xFFB3261E),
  );
}

abstract final class Neon {
  static Palette _now = Palette.dark;

  /// Mengganti warna yang dibaca semua layar. Pemanggil membangunnya ulang.
  static void use(Palette palette) => _now = palette;
  static Palette get palette => _now;

  static bool get light => _now.brightness == Brightness.light;
  static bool get amoled => identical(_now, Palette.amoled);
  static Brightness get brightness => _now.brightness;

  /// Latar yang diberi sedikit warna. AMOLED tetap hitam; tepinya yang berwarna.
  static Color tint(Color color, double alpha) =>
      amoled ? ink : Color.alphaBlend(color.withValues(alpha: alpha), ink);
  static Color get ink => _now.ink;
  static Color get surface => _now.surface;
  static Color get line => _now.line;
  static Color get edge => _now.edge;
  static Color get idle => _now.idle;
  static Color get track => _now.track;
  static Color get text => _now.text;
  static Color get textSoft => _now.textSoft;
  static Color get magenta => _now.magenta;
  static Color get orange => _now.orange;
  static Color get warning => _now.warning;
  static Color get violet => _now.violet;
  static Color get cyan => _now.cyan;
  static Color get blue => _now.blue;
  static Color get careful => _now.careful;
  static Color get system => _now.system;
  static Color get downloads => _now.downloads;
  static Color get other => _now.other;
  static Color get hot => _now.hot;
  static Color get flash => _now.flash;
  static Color get failure => _now.failure;

  /// Warna partikel sampah.
  static List<Color> get particles => [magenta, orange, violet];

  static const display = 'Oxanium';

  static ThemeData theme() {
    // Dialog dan menu di tema gelap memakai warna latar, di tema Terang putih.
    final raised = light ? surface : ink;
    final scheme = ColorScheme(
      brightness: brightness,
      primary: cyan,
      onPrimary: ink,
      secondary: magenta,
      onSecondary: ink,
      error: orange,
      onError: ink,
      surface: ink,
      onSurface: text,
      onSurfaceVariant: textSoft,
      surfaceContainerLow: raised,
      surfaceContainer: raised,
      surfaceContainerHigh: raised,
      outline: edge,
      // Tema Gelap memakai bawaan Flutter sejak awal, jadi dibiarkan putih.
      outlineVariant: identical(_now, Palette.dark)
          ? const Color(0xFFFFFFFF)
          : edge,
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
            bodyLarge: TextStyle(
              fontFamily: 'Manrope',
              fontSize: 16,
              fontWeight: FontWeight.w600,
              height: 1.35,
              color: text,
            ),
            bodyMedium: TextStyle(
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
        side: BorderSide(color: textSoft, width: 1.5),
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? magenta
              : Colors.transparent,
        ),
        checkColor: WidgetStatePropertyAll(ink),
      ),
    );
  }

  static TextStyle _display(double size, FontWeight weight, {double? height}) =>
      TextStyle(
        fontFamily: display,
        fontSize: size,
        fontWeight: weight,
        height: height,
        color: text,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
}
