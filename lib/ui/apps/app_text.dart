import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../theme.dart';

/// Nama, ikon, dan warna tiap tingkat. Teks dan ikonnya selalu ditampilkan,
/// jadi warnanya tidak pernah menjadi satu-satunya pembeda.
extension AppRiskStyle on AppRisk {
  String get label => switch (this) {
    AppRisk.safe => 'Aman dihapus',
    AppRisk.careful => 'Hati-hati',
    AppRisk.risky => 'Berisiko',
    AppRisk.danger => 'Bahaya',
    AppRisk.unknown => 'Belum dikenal',
  };

  IconData get icon => switch (this) {
    AppRisk.safe => Icons.check_circle_outline,
    AppRisk.careful => Icons.info_outline,
    AppRisk.risky => Icons.warning_amber,
    AppRisk.danger => Icons.dangerous_outlined,
    AppRisk.unknown => Icons.help_outline,
  };

  Color get color => switch (this) {
    AppRisk.safe => Neon.cyan,
    AppRisk.careful => const Color(0xFFFFD23F),
    AppRisk.risky => Neon.orange,
    AppRisk.danger => Neon.magenta,
    AppRisk.unknown => Neon.textSoft,
  };

  String get meaning => switch (this) {
    AppRisk.safe =>
      'Menurut daftar keamanan, HP tetap berjalan normal tanpa aplikasi ini.',
    AppRisk.careful =>
      'Bisa mematikan satu fitur. Baca penjelasannya sebelum menghapus.',
    AppRisk.risky =>
      'Bisa merusak fungsi penting. Pada sebagian HP bisa membuatnya gagal '
          'menyala.',
    AppRisk.danger => 'Dibutuhkan Android supaya HP bisa dipakai.',
    AppRisk.unknown =>
      'Tidak ada di daftar keamanan, jadi akibat menghapusnya tidak '
          'diketahui.',
  };
}

enum AppOrigin {
  all('Semua'),
  system('Bawaan'),
  user('Dipasang sendiri');

  const AppOrigin(this.label);
  final String label;
}

/// Tingkat hanya berlaku untuk aplikasi bawaan dan yang ada di daftar;
/// aplikasi yang dipasang sendiri memang tidak didaftar.
bool showsRisk(ManagedApp app) => app.system || app.risk != AppRisk.unknown;

/// Pencarian menurut nama atau nama paket; tiap kata harus cocok.
List<ManagedApp> filterApps(
  List<ManagedApp> apps, {
  required bool installed,
  String query = '',
  AppOrigin origin = AppOrigin.all,
  AppRisk? risk,
}) {
  final words = query.toLowerCase().split(RegExp(r'\s+'));
  return [
    for (final app in apps)
      if (app.installed == installed &&
          (origin == AppOrigin.all ||
              app.system == (origin == AppOrigin.system)) &&
          (risk == null || (app.risk == risk && showsRisk(app))) &&
          words.every(
            (word) =>
                app.label.toLowerCase().contains(word) ||
                app.packageName.toLowerCase().contains(word),
          ))
        app,
  ];
}

/// Daftar aplikasi yang dihapus sebagai teks, termasuk cara memulihkannya.
String exportRemoved(List<ManagedApp> removed) => [
  'Aplikasi bawaan yang dihapus (${removed.length})',
  for (final app in removed) '${app.label} | ${app.packageName}',
  '',
  'Pulihkan dari PC:',
  for (final app in removed)
    'adb shell cmd package install-existing --user 0 ${app.packageName}',
].join('\n');

String listDateText(String date) {
  final parts = date.split('-').map(int.tryParse).toList();
  const months = [
    'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', //
    'Agustus', 'September', 'Oktober', 'November', 'Desember',
  ];
  if (parts.length != 3 || parts.contains(null)) return date;
  final month = parts[1]!;
  if (month < 1 || month > 12) return date;
  return '${parts[2]} ${months[month - 1]} ${parts[0]}';
}
