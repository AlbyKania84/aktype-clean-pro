import 'package:flutter/foundation.dart';

import '../../data/cleaner_repository.dart';

/// Aplikasi yang ditawarkan untuk satu perintah.
enum AppsFor {
  change('Aplikasi yang dilindungi Manajer aplikasi tidak ditampilkan.'),
  disable('Aplikasi yang dilindungi Manajer aplikasi tidak ditampilkan.'),
  stop('Semua aplikasi yang terpasang dan aktif.'),
  removed('Aplikasi bawaan yang pernah dihapus untuk pengguna ini.'),
  disabled('Aplikasi yang sedang nonaktif.');

  const AppsFor(this.detail);
  final String detail;

  static const own = 'id.abukania.aktype_clean_pro';

  bool offers(ManagedApp app) {
    if (app.packageName == own) return false;
    return switch (this) {
      change => app.installed && app.locked == null,
      disable => app.installed && app.enabled && app.locked == null,
      stop => app.installed && app.enabled,
      removed => !app.installed && app.system,
      disabled => app.installed && !app.enabled,
    };
  }
}

@immutable
class ReadyCommand {
  const ReadyCommand(this.command, {this.label, this.apps});

  /// PKG diganti nama paket yang dipilih.
  final String command;

  /// Tulisan tombol kebalikannya.
  final String? label;
  final AppsFor? apps;

  String fill(String packageName) => command.replaceAll('PKG', packageName);
}

@immutable
class ReadyRow {
  const ReadyRow(this.name, this.detail, this.main, [this.reverse]);
  final String name;
  final String detail;
  final ReadyCommand main;
  final ReadyCommand? reverse;
}

const _animations = [
  'window_animation_scale',
  'transition_animation_scale',
  'animator_duration_scale',
];

String _animate(List<String> speeds) => [
  for (final (i, name) in _animations.indexed)
    'settings put global $name ${speeds[i]}',
].join('; ');

/// Isi laci Siap pakai. [animation] kecepatan sebelum animasi dimatikan.
Map<String, List<ReadyRow>> readyCommands(List<String> animation) => {
  'Aplikasi': const [
    ReadyRow(
      'Hapus aplikasi',
      'Menghapus aplikasi dan datanya.',
      ReadyCommand('pm uninstall --user 0 PKG', apps: AppsFor.change),
      ReadyCommand(
        'cmd package install-existing PKG',
        label: 'Pulihkan bawaan',
        apps: AppsFor.removed,
      ),
    ),
    ReadyRow(
      'Nonaktifkan aplikasi',
      'Aplikasi mati dan hilang dari menu. Datanya tetap ada.',
      ReadyCommand('pm disable-user --user 0 PKG', apps: AppsFor.disable),
      ReadyCommand(
        'pm enable PKG',
        label: 'Aktifkan lagi',
        apps: AppsFor.disabled,
      ),
    ),
    ReadyRow(
      'Hentikan paksa',
      'Menutup aplikasi sampai dibuka lagi. Notifikasinya ikut berhenti.',
      ReadyCommand('am force-stop PKG', apps: AppsFor.stop),
    ),
    ReadyRow(
      'Kosongkan data',
      'Aplikasi kembali seperti baru. Akun, pengaturan, dan isinya hilang.',
      ReadyCommand('pm clear PKG', apps: AppsFor.change),
    ),
  ],
  'Fitur HP': [
    ReadyRow(
      'Matikan animasi',
      'Perpindahan layar terasa lebih cepat.',
      ReadyCommand(_animate(const ['0', '0', '0'])),
      ReadyCommand(_animate(animation), label: 'Kembalikan'),
    ),
    const ReadyRow(
      'Matikan Bluetooth',
      'Headset dan jam tangan ikut terputus.',
      ReadyCommand('svc bluetooth disable'),
      ReadyCommand('svc bluetooth enable', label: 'Nyalakan'),
    ),
    const ReadyRow(
      'Matikan data seluler',
      'Internet hanya lewat Wi-Fi sampai dinyalakan lagi.',
      ReadyCommand('svc data disable'),
      ReadyCommand('svc data enable', label: 'Nyalakan'),
    ),
    const ReadyRow(
      'Mode gelap',
      'Tampilan gelap untuk seluruh HP.',
      ReadyCommand('cmd uimode night yes'),
      ReadyCommand('cmd uimode night no', label: 'Mode terang'),
    ),
    const ReadyRow(
      'Mulai ulang HP',
      'Semua aplikasi ditutup dan HP menyala lagi dari awal.',
      ReadyCommand('reboot'),
    ),
  ],
  'Lihat info': const [
    ReadyRow(
      'Keadaan baterai',
      'Isi, suhu, dan tegangan saat ini.',
      ReadyCommand('dumpsys battery'),
    ),
    ReadyRow(
      'Aplikasi yang dipasang sendiri',
      'Nama paket semua aplikasi selain bawaan.',
      ReadyCommand('pm list packages -3'),
    ),
    ReadyRow(
      'Ruang penyimpanan',
      'Terpakai dan tersisa di memori internal.',
      ReadyCommand('df -h /data'),
    ),
    ReadyRow(
      'Model HP',
      'Nama model dari pabriknya.',
      ReadyCommand('getprop ro.product.model'),
    ),
    ReadyRow(
      'Proses yang berjalan',
      'Semua proses beserta nomornya.',
      ReadyCommand('ps -A'),
    ),
    ReadyRow(
      'Catatan sistem',
      'Terus berjalan sampai Anda menekan Hentikan.',
      ReadyCommand('logcat'),
    ),
  ],
};

/// Xiaomi menolak sebagian perintah walau ADB sudah tersambung.
String? xiaomiHint(String command, Iterable<String> output) {
  if (!RegExp(r'\b(settings|pm|cmd|svc|am|input)\b').hasMatch(command)) {
    return null;
  }
  final refused = RegExp(
    'SecurityException|Permission Denial|USER_RESTRICTED|'
    'WRITE_SECURE_SETTINGS',
  );
  return output.any(refused.hasMatch)
      ? 'Di HP Xiaomi, perintah seperti ini bisa ditolak sampai "Debugging USB '
            '(Setelan keamanan)" dinyalakan di Opsi pengembang.'
      : null;
}
