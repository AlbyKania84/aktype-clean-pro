import 'package:material_ui/material_ui.dart';

import '../data/cleaner_repository.dart';
import 'support_screen.dart';
import 'theme.dart';
import 'widgets.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({
    required this.version,
    required this.onSupport,
    required this.repository,
    super.key,
  });

  /// Dari paket yang terpasang; null bila tidak terbaca.
  final String? version;
  final VoidCallback onSupport;
  final CleanerRepository repository;

  static const _logo = 'assets/images/aktype_studio.png';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tentang aplikasi')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32).aboveNav(context),
        children: [
          Center(
            child: Image.asset(
              _logo,
              width: 220,
              semanticLabel: 'Aktype Studio',
            ),
          ),
          const SizedBox(height: 28),
          Text(
            'Aktype Clean Pro',
            style: Theme.of(context).textTheme.headlineSmall,
            textAlign: TextAlign.center,
          ),
          if (version != null)
            Text(
              'Versi $version',
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
          const SizedBox(height: 28),
          _section(
            context,
            'Cara kerja',
            'Lewat Shizuku, ADB bawaan, atau root, aplikasi ini meminta '
                'Android menghapus cache semua aplikasi sekaligus. Perintahnya '
                'sama di ketiga jalur. Ruang kosong diukur sebelum dan sesudahnya, '
                'dan angka yang tampil berasal dari pengukuran itu.',
          ),
          _section(
            context,
            'Yang dihapus',
            'Dalam mode Hanya cache, hanya cache aplikasi. Permintaan menghapus '
                'file apa pun ditolak sampai Anda mengaktifkan mode Lengkap. '
                'Di mode Lengkap, juga file sisa yang Anda centang: APK di '
                'folder Download memori internal, log dan file sementara lama, '
                'folder kosong, serta folder aplikasi yang sudah dicopot. APK '
                'di tempat lain tidak dianggap sisa. Folder kosong dihapus '
                'tanpa isi: bila ternyata berisi, Android menolaknya. Di Analisis penyimpanan, hanya yang Anda '
                'pilih dan setujui: foto, video, dan audio yang terdaftar di '
                'galeri masuk sampah Android, file lain dihapus permanen. '
                'Aturannya sama untuk kartu SD. Pembersihan cache dan file sisa '
                'tidak menyentuh kartu SD.',
          ),
          _section(
            context,
            'File duplikat',
            'Hanya file yang seluruh isinya sama persis, bukan foto yang mirip. '
                'Tidak ada yang tercentang otomatis. Satu salinan disimpan dan '
                'dibandingkan lagi tepat sebelum menghapus, kecuali untuk '
                'kelompok yang sengaja Anda pilih semuanya dan setujui dua '
                'kali.',
          ),
          _section(
            context,
            'Manajer aplikasi',
            'Menghapus aplikasi untuk pengguna ini saja, hanya di mode Lengkap '
                'dan setelah disetujui. Aplikasi bawaan bisa dipulihkan, tetapi '
                'datanya tidak. Paket yang dibutuhkan Android dikunci. Tingkat '
                'risikonya dari daftar Universal Android Debloater NG (GPL-3.0) '
                'yang disertakan di aplikasi ini, tidak diunduh.',
          ),
          _section(
            context,
            'Yang tidak disentuh',
            'Akun dan data aplikasi, kecuali aplikasi yang Anda hapus sendiri. '
                'Foto, video, dokumen, dan isi WhatsApp '
                'tidak pernah dianggap sampah atau dipilih otomatis. '
                'Android bisa menolak menghapus sebagian cache, dan aplikasi '
                'akan membuat cache baru saat dipakai lagi.',
          ),
          _section(
            context,
            'Riwayat',
            'Setiap penghapusan sejak versi 1.5.0 dicatat di HP ini sebelum '
                'dimulai, lalu dilengkapi hasilnya. Bila catatan tidak bisa '
                'ditulis, penghapusan tidak dijalankan.',
          ),
          _section(
            context,
            'Izin internet',
            'Android mewajibkan izin internet untuk sambungan apa pun, termasuk '
                'ke ADB di HP ini sendiri. Hanya untuk itu izinnya dipakai: '
                'alamat selain HP ini ditolak, dan aplikasi tidak mengirim data '
                'ke luar. Tautan di Dukung pengembang dibuka di browser atau '
                'aplikasi lain, di luar aplikasi ini, dan hanya bila ditekan.',
          ),
          _section(
            context,
            'Lisensi',
            'Hak cipta (C) 2026 Aktype Studio. Kode aplikasi ini berlisensi GNU '
                'General Public License v3.0: boleh dipakai, diubah, dan '
                'disebarkan, asal hasil yang disebarkan juga terbuka dengan '
                'lisensi yang sama. Tanpa jaminan apa pun.',
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => openOutside(context, repository, sourceCode),
              icon: const Icon(Icons.code),
              label: const Text('Buka kode sumber'),
            ),
          ),
          const SizedBox(height: 16),
          NeonButton(label: 'Dukung pengembang', onPressed: onSupport),
          const SizedBox(height: 14),
          NeonButton(
            label: 'Lisensi sumber terbuka',
            color: Neon.cyan,
            onPressed: () => showLicensePage(
              context: context,
              applicationName: 'Aktype Clean Pro',
              applicationVersion: version,
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(BuildContext context, String title, String body) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(body, style: Theme.of(context).textTheme.bodyMedium),
      ],
    ),
  );
}
