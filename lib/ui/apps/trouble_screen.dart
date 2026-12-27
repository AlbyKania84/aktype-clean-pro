import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets.dart';

/// Cara mengembalikan aplikasi bila HP bermasalah setelah menghapusnya.
class TroubleScreen extends StatelessWidget {
  const TroubleScreen({super.key});

  static const command =
      'adb shell cmd package install-existing --user 0 nama.paket';

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget part(String title, String detail) => Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: text.titleMedium),
          const SizedBox(height: 6),
          Text(detail, style: text.bodyMedium?.copyWith(color: Neon.text)),
        ],
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Bila HP bermasalah')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32).aboveNav(context),
        children: [
          part(
            'HP masih bisa dibuka',
            'Buka Manajer aplikasi, pilih tab Sudah dihapus, centang '
                'aplikasinya, lalu tekan Pulihkan. Setelah itu nyalakan ulang '
                'HP.',
          ),
          part(
            'Layar bermasalah, tetapi HP terbaca di PC',
            'Sambungkan ke PC yang debugging USB-nya sudah Anda izinkan '
                'sebelumnya, lalu jalankan perintah ini dengan nama paket yang '
                'dihapus:',
          ),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Neon.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Neon.line),
            ),
            child: SelectableText(
              command,
              style: text.bodyMedium?.copyWith(
                color: Neon.cyan,
                fontFamily: 'monospace',
              ),
            ),
          ),
          const SizedBox(height: 22),
          part(
            'HP terus menyala ulang',
            'Bila adb tidak tersambung, biasanya yang tersisa adalah reset '
                'pabrik lewat mode pemulihan. Aplikasi bawaan kembali, tetapi '
                'semua data di HP terhapus. Karena itu cadangkan data penting '
                'sebelum menghapus aplikasi yang Berisiko atau Belum dikenal.',
          ),
          part(
            'Yang tidak bisa dikembalikan',
            'Data aplikasi yang sudah dihapus, dan aplikasi yang Anda pasang '
                'sendiri. Pembaruan sistem dapat memasang lagi aplikasi '
                'bawaan yang sudah dihapus.',
          ),
          Text(
            'Simpan daftar aplikasi yang dihapus di tempat lain, misalnya '
            'catatan di PC. Tombol salinnya ada di tab Sudah dihapus.',
            style: text.bodyMedium,
          ),
        ],
      ),
    );
  }
}
