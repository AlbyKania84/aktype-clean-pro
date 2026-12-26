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
            Text('Lokasi', style: Theme.of(context).textTheme.bodyLarge),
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

Future<void> showDeleteReport(BuildContext context, DeleteReport report) {
  final body = Theme.of(context).textTheme.bodyMedium;
  final change = report.freeAfter - report.freeBefore;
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
    if (report.failed.isNotEmpty)
      '${countFiles(report.failed.length)} gagal dihapus.',
    'Ruang kosong ${formatMegabytes(report.freeBefore)} menjadi '
        '${formatMegabytes(report.freeAfter)} '
        '(${change < 0 ? '−' : '+'}${formatBytes(change.abs())}).',
  ];
  final done = report.deletedCount + report.trashedCount;
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: Neon.surface,
      title: Text(
        done == 0
            ? 'Tidak ada yang dihapus'
            : report.failed.isEmpty
            ? 'Selesai'
            : 'Selesai sebagian',
      ),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final line in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(line, style: body?.copyWith(color: Neon.text)),
              ),
            for (final item in report.failed.take(10))
              Text('${shortPath(item.path)}: ${item.reason}', style: body),
            if (report.failed.length > 10)
              Text('dan ${report.failed.length - 10} lagi', style: body),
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
