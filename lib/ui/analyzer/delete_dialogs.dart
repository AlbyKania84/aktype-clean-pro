import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../../util/format.dart';
import '../theme.dart';
import 'category_style.dart';

/// Menampilkan isi persis yang akan dihapus. Hanya benar bila disetujui.
Future<bool> confirmDelete(BuildContext context, DeletePlan plan) async {
  final body = Theme.of(context).textTheme.bodyMedium;
  final permanent = plan.permanentCount > 0;
  final approved = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: Neon.surface,
      title: Text(
        permanent
            ? 'Hapus ${countFiles(plan.permanentCount + plan.trashCount)}?'
            : 'Pindahkan ${countFiles(plan.trashCount)} ke sampah?',
      ),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Ukuran total '
              '${formatBytes(plan.permanentBytes + plan.trashBytes)}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            if (permanent) ...[
              Text(
                '${countFiles(plan.permanentCount)} '
                '(${formatBytes(plan.permanentBytes)}) dihapus permanen dan '
                'tidak bisa dikembalikan.',
                style: body?.copyWith(
                  color: Neon.orange,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (plan.trashCount > 0) ...[
              Text(
                '${countFiles(plan.trashCount)} '
                '(${formatBytes(plan.trashBytes)}) dipindahkan ke sampah '
                'Android dan bisa dipulihkan sekitar 30 hari. Ruangnya baru '
                'kosong setelah sampah dihapus tetap.',
                style: body?.copyWith(color: Neon.text),
              ),
              const SizedBox(height: 12),
            ],
            Text(
              plan.volume == null ? 'Lokasi' : 'Lokasi di ${plan.volume}',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            for (final path in plan.locations.take(6))
              Text(path.isEmpty ? 'Penyimpanan' : path, style: body),
            if (plan.locations.length > 6)
              Text('dan ${plan.locations.length - 6} folder lain', style: body),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Batal'),
        ),
        TextButton(
          onPressed: plan.permanentCount + plan.trashCount == 0
              ? null
              : () => Navigator.of(context).pop(true),
          style: TextButton.styleFrom(foregroundColor: Neon.magenta),
          child: Text(permanent ? 'Hapus permanen' : 'Pindahkan'),
        ),
      ],
    ),
  );
  return approved ?? false;
}

/// Tiap salinan yang dihapus, ke mana perginya, dan salinan yang disimpan.
Future<bool> confirmDuplicates(BuildContext context, DuplicatePlan plan) async {
  final text = Theme.of(context).textTheme;
  final body = text.bodyMedium;
  final permanent = plan.items.where((item) => !item.goesToTrash).toList();
  final trashed = plan.items.where((item) => item.goesToTrash).toList();
  int size(List<DuplicatePlanItem> items) =>
      items.fold(0, (sum, item) => sum + item.bytes);
  Widget line(String line, Color color) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      line,
      style: body?.copyWith(color: color, fontWeight: FontWeight.w700),
    ),
  );
  final approved = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: Neon.surface,
      title: Text(
        permanent.isNotEmpty
            ? 'Hapus ${countFiles(plan.items.length)}?'
            : 'Pindahkan ${countFiles(trashed.length)} ke sampah?',
      ),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (permanent.isNotEmpty)
              line(
                '${countFiles(permanent.length)} '
                '(${formatBytes(size(permanent))}) dihapus permanen dan tidak '
                'bisa dikembalikan.',
                Neon.orange,
              ),
            if (trashed.isNotEmpty)
              line(
                '${countFiles(trashed.length)} (${formatBytes(size(trashed))}) '
                'dipindahkan ke sampah Android. Ruangnya baru kosong setelah '
                'sampah dihapus tetap.',
                Neon.text,
              ),
            if (plan.items.any((item) => item.place == CopyPlace.whatsapp))
              line(
                'Ada file di folder WhatsApp. Medianya bisa hilang dari chat, '
                'walau salinannya masih ada di folder lain.',
                Neon.orange,
              ),
            if (plan.items.any((item) => item.place == CopyPlace.appFolder))
              line(
                'Ada file di folder milik aplikasi lain. Aplikasi itu mungkin '
                'tidak menemukannya lagi.',
                Neon.orange,
              ),
            if (plan.items.any(
              (item) => item.keptPath != null && item.volume != item.keptVolume,
            ))
              line(
                'Ada salinan di penyimpanan yang berbeda. Salah satunya mungkin '
                'cadangan.',
                Neon.orange,
              ),
            for (final item in [...permanent, ...trashed].take(8))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      placedPath(item.path, item.volume),
                      style: text.bodyLarge,
                    ),
                    Text(
                      item.goesToTrash
                          ? 'Ke sampah Android'
                          : 'Dihapus permanen',
                      style: body?.copyWith(
                        color: item.goesToTrash ? Neon.magenta : Neon.orange,
                      ),
                    ),
                    if (item.keptPath case final kept?)
                      Text(
                        'Disimpan: ${placedPath(kept, item.keptVolume)}',
                        style: body?.copyWith(color: Neon.cyan),
                      )
                    else
                      Text(
                        'Tidak ada salinan yang tersisa',
                        style: body?.copyWith(color: Neon.orange),
                      ),
                  ],
                ),
              ),
            if (plan.items.length > 8)
              Text('dan ${plan.items.length - 8} file lain', style: body),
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
          child: Text(permanent.isNotEmpty ? 'Hapus permanen' : 'Pindahkan'),
        ),
      ],
    ),
  );
  return approved ?? false;
}

/// Salinan terakhir satu kelompok. Tidak pernah terpilih hanya dengan satu ketukan.
Future<bool> confirmLastCopy(BuildContext context, DuplicateGroup group) =>
    _ask(
      context,
      title: 'Pilih semua salinan?',
      lines: [
        'Ini salinan terakhir yang masih disimpan. Bila dipilih juga, '
            '${countFiles(group.copies.length)} di kelompok ini dihapus dan '
            'tidak ada salinan yang tersisa.',
      ],
      action: 'Pilih semuanya',
    );

/// Persetujuan tersendiri untuk kelompok yang dihapus tanpa sisa.
Future<bool> confirmGone(BuildContext context, DuplicatePlan plan) async {
  final gone = plan.items.where((item) => item.keptPath == null).toList();
  if (gone.isEmpty) return true;
  final trashed = gone.where((item) => item.goesToTrash).length;
  final lost = gone.length - trashed;
  return _ask(
    context,
    title: 'Hapus tanpa menyisakan salinan?',
    lines: [
      'Semua salinan dari ${countFiles(gone.length)} ini dihapus. Tidak ada '
          'yang tersisa di HP.',
      if (lost > 0)
        '${countFiles(lost)} hilang selamanya dan tidak bisa dikembalikan.',
      if (trashed > 0)
        '${countFiles(trashed)} masuk sampah Android dan hilang selamanya '
            'setelah sekitar 30 hari.',
    ],
    action: 'Hapus semua salinan',
  );
}

Future<bool> _ask(
  BuildContext context, {
  required String title,
  required List<String> lines,
  required String action,
}) async {
  final body = Theme.of(context).textTheme.bodyMedium;
  final approved = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: Neon.surface,
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (index, line) in lines.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  line,
                  style: body?.copyWith(
                    color: index == 0 ? Neon.text : Neon.orange,
                    fontWeight: index == 0 ? null : FontWeight.w700,
                  ),
                ),
              ),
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
          child: Text(action),
        ),
      ],
    ),
  );
  return approved ?? false;
}

String reportTitle(DeleteReport report) =>
    report.deletedCount + report.trashedCount == 0
    ? 'Tidak ada yang dihapus'
    : report.failed.isEmpty
    ? 'Selesai'
    : 'Selesai sebagian';

List<Widget> reportContent(BuildContext context, DeleteReport report) {
  final body = Theme.of(context).textTheme.bodyMedium;
  final lines = [
    if (report.cancelled)
      'Izin Android ditolak, jadi tidak ada file lain yang dihapus.',
    if (report.deletedCount > 0)
      '${countFiles(report.deletedCount)} dihapus permanen '
          '(${formatBytes(report.deletedBytes)}).',
    if (report.trashedCount > 0)
      '${countFiles(report.trashedCount)} masuk sampah Android '
          '(${formatBytes(report.trashedBytes)}). Ruangnya belum kosong sampai '
          'sampah dihapus tetap.',
    ...report.warnings,
    if (report.failed.isNotEmpty)
      '${countFiles(report.failed.length)} gagal dihapus.',
    for (final space in report.spaces)
      '${spaceText(space)} (${space.after < space.before ? '−' : '+'}'
          '${formatBytes((space.after - space.before).abs())}).',
  ];
  return [
    for (final line in lines)
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(line, style: body?.copyWith(color: Neon.text)),
      ),
    for (final item in report.failed.take(10))
      Text('${shortPath(item.path)}: ${item.reason}', style: body),
    if (report.failed.length > 10)
      Text('dan ${report.failed.length - 10} lagi', style: body),
  ];
}

Future<void> showDeleteReport(BuildContext context, DeleteReport report) =>
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Neon.surface,
        title: Text(reportTitle(report)),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: reportContent(context, report),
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
