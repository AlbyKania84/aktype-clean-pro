import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../theme.dart';
import 'app_text.dart';

/// Paket yang disetujui, dan mana yang disetujui satu per satu. Null bila
/// dibatalkan.
typedef AppConsent = ({List<String> packages, List<String> consented});

/// Aplikasi berisiko ditanyakan satu per satu, sisanya dalam satu daftar.
Future<AppConsent?> confirmRemoval(
  BuildContext context,
  List<ManagedApp> apps,
) async {
  final own = apps.where((app) => app.needsOwnConsent).toList();
  final shared = apps.where((app) => !app.needsOwnConsent).toList();
  final consented = <String>[];
  for (final app in own) {
    if (!context.mounted) return null;
    final answer = await _askRisky(context, app, own.length + shared.length);
    if (answer == null) return null;
    if (answer) consented.add(app.packageName);
  }
  if (shared.isNotEmpty) {
    if (!context.mounted) return null;
    if (!await _askShared(context, shared)) return null;
  }
  final packages = [for (final app in shared) app.packageName, ...consented];
  return packages.isEmpty ? null : (packages: packages, consented: consented);
}

const _systemEffect =
    'Dihapus untuk pengguna ini saja. Datanya ikut terhapus dan tidak kembali '
    'saat aplikasinya dipulihkan. Berkas aslinya tetap ada di partisi sistem, '
    'jadi yang bertambah hanya ruang bekas datanya.';
const _userEffect =
    'Aplikasi dan datanya dihapus permanen. Tidak bisa dipulihkan dari sini; '
    'Anda harus memasangnya lagi dari sumbernya.';

Future<bool> _askShared(BuildContext context, List<ManagedApp> apps) async {
  final body = Theme.of(context).textTheme.bodyMedium;
  final system = apps.where((app) => app.system).toList();
  final user = apps.where((app) => !app.system).toList();
  final answer = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: Neon.surface,
      title: Text('Hapus ${apps.length} aplikasi?'),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (group, title, effect) in [
              (system, 'Bawaan HP', _systemEffect),
              (user, 'Dipasang sendiri', _userEffect),
            ])
              if (group.isNotEmpty) ...[
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                Text(effect, style: body?.copyWith(color: Neon.orange)),
                const SizedBox(height: 8),
                for (final app in group)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      showsRisk(app)
                          ? '${app.label} (${app.risk.label})'
                          : app.label,
                      style: body?.copyWith(color: Neon.text),
                    ),
                  ),
                const SizedBox(height: 8),
              ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Batal'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: TextButton.styleFrom(foregroundColor: Neon.magenta),
          child: const Text('Hapus'),
        ),
      ],
    ),
  );
  return answer ?? false;
}

/// Benar bila disetujui, salah bila dilewati, null bila semuanya dibatalkan.
Future<bool?> _askRisky(BuildContext context, ManagedApp app, int total) {
  final body = Theme.of(context).textTheme.bodyMedium;
  var understood = false;
  return showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        backgroundColor: Neon.surface,
        title: Text('Hapus ${app.label}?'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${app.risk.label}. ${app.risk.meaning}', style: body),
              const SizedBox(height: 10),
              Text(
                'HP bisa gagal menyala dan mungkin perlu reset pabrik, yang '
                'menghapus semua data di HP. Cadangkan dulu data penting Anda.',
                style: body?.copyWith(
                  color: Neon.orange,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Text(app.system ? _systemEffect : _userEffect, style: body),
              CheckboxListTile(
                value: understood,
                onChanged: (value) =>
                    setState(() => understood = value ?? false),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text('Saya paham risikonya', style: body),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Batal'),
          ),
          if (total > 1)
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Lewati ini'),
            ),
          TextButton(
            onPressed: understood
                ? () => Navigator.of(context).pop(true)
                : null,
            style: TextButton.styleFrom(foregroundColor: Neon.magenta),
            child: const Text('Hapus'),
          ),
        ],
      ),
    ),
  );
}

Future<void> showAppReport(
  BuildContext context,
  AppActionReport report, {
  required bool restored,
  Set<String> system = const {},
}) {
  final body = Theme.of(context).textTheme.bodyMedium;
  final done = report.items.where((item) => item.done).length;
  final restorable = report.items.any(
    (item) => item.done && system.contains(item.packageName),
  );
  final failed = report.items.where((item) => !item.done).toList();
  final verb = restored ? 'dipulihkan' : 'dihapus';
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: Neon.surface,
      title: Text(
        report.stopped != null
            ? 'Terhenti di tengah'
            : done == 0
            ? 'Tidak ada yang $verb'
            : '$done aplikasi $verb',
      ),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (report.stopped case final reason?) ...[
              Text(
                '$reason. $done aplikasi sudah $verb, sisanya tidak dilanjutkan.',
                style: body?.copyWith(color: Neon.orange),
              ),
              const SizedBox(height: 8),
            ],
            for (final item in report.items.where((item) => item.done))
              Text(item.label, style: body?.copyWith(color: Neon.text)),
            for (final item in failed) ...[
              const SizedBox(height: 8),
              Text(
                '${item.label} gagal: ${item.reason ?? 'tanpa alasan'}',
                style: body?.copyWith(color: Neon.orange),
              ),
            ],
            if (!restored && restorable) ...[
              const SizedBox(height: 12),
              Text(
                'Aplikasi bawaan bisa dikembalikan di tab Sudah dihapus.',
                style: body,
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Tutup'),
        ),
      ],
    ),
  );
}
