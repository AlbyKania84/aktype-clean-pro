import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/cleaner_repository.dart';
import 'theme.dart';
import 'widgets.dart';

const sourceCode = 'https://github.com/AlbyKania84/aktype-clean-pro';

/// Membuka tautan di luar aplikasi, atau menawarkan salin bila tidak bisa.
Future<void> openOutside(
  BuildContext context,
  CleanerRepository repository,
  String address,
) async {
  var opened = false;
  try {
    opened = await repository.openLink(address);
  } on CleanerException {
    // Ditangani sama seperti tidak ada aplikasi yang bisa membukanya.
  }
  if (opened || !context.mounted) return;
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: const Text('Tidak ada browser untuk membuka tautan ini.'),
        action: SnackBarAction(
          label: 'Salin tautan',
          onPressed: () => Clipboard.setData(ClipboardData(text: address)),
        ),
      ),
    );
}

/// Hanya terbuka bila dipilih pengguna. Sisi Android menolak alamat lain.
class SupportScreen extends StatelessWidget {
  const SupportScreen({required this.repository, super.key});
  final CleanerRepository repository;

  static const _saweria = 'https://saweria.co/Doniiskha';
  static const _links = [
    (
      title: 'Facebook',
      icon: Icons.people_outline,
      address: 'https://www.facebook.com/share/1CtaFm7FfV/',
    ),
    (
      title: 'Instagram',
      icon: Icons.photo_camera_outlined,
      address: 'https://www.instagram.com/doniiskha',
    ),
    (title: 'GitHub', icon: Icons.code, address: sourceCode),
  ];

  Future<void> _open(BuildContext context, String address) =>
      openOutside(context, repository, address);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Dukung pengembang')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32).aboveNav(context),
        children: [
          Center(
            child: Image.asset(
              'assets/images/aktype_studio.png',
              width: 200,
              semanticLabel: 'Aktype Studio',
            ),
          ),
          const SizedBox(height: 28),
          Text(
            'Aplikasi ini gratis. Dukungan bersifat sukarela dan tidak membuka '
            'fitur tambahan.',
            style: text.bodyLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          NeonButton(
            label: 'Dukung lewat Saweria',
            onPressed: () => _open(context, _saweria),
          ),
          const SizedBox(height: 28),
          for (final link in _links)
            LinkRow(
              leading: Icon(link.icon, color: Neon.cyan),
              title: link.title,
              detail: link.address.replaceFirst(RegExp('https://(www.)?'), ''),
              value: '',
              onTap: () => _open(context, link.address),
            ),
          const SizedBox(height: 20),
          Text(
            'Tautan dibuka di browser atau aplikasi lain, di luar Aktype Clean '
            'Pro. Aplikasi ini tidak mengirim data apa pun ke sana.',
            style: text.bodyMedium,
          ),
        ],
      ),
    );
  }
}
