import 'package:material_ui/material_ui.dart';

import '../../util/format.dart';
import '../cleaner_view_model.dart';
import '../history_text.dart';
import '../theme.dart';
import '../widgets.dart';

class HomePanel extends StatelessWidget {
  const HomePanel({
    required this.model,
    required this.onDetails,
    required this.onPermissions,
    required this.onClean,
    required this.onScan,
    required this.onMode,
    required this.onHistory,
    super.key,
  });

  final CleanerViewModel model;
  final VoidCallback onDetails;
  final VoidCallback onPermissions;
  final VoidCallback onClean;
  final VoidCallback onScan;
  final VoidCallback onMode;
  final VoidCallback onHistory;

  @override
  Widget build(BuildContext context) {
    final scan = model.scan;
    final error = model.error;
    final rows = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (error != null)
          Notice(text: 'Gagal: $error')
        else if (model.permissions != null && !model.permissionsComplete)
          Notice(
            text: 'Beberapa izin belum aktif, jadi hasilnya belum lengkap.',
            action: 'Atur izin',
            onTap: onPermissions,
          ),
        const SizedBox(height: 8),
        // Latar pekat, supaya partikel cincin tidak lewat di belakang tulisan.
        Material(
          color: Neon.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Neon.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Column(
              children: [
                LinkRow(
                  leading: const Icon(
                    Icons.cleaning_services_outlined,
                    color: Neon.magenta,
                  ),
                  title: 'Cache aplikasi',
                  detail: scan?.cacheMeasured ?? false
                      ? [
                          '${scan!.apps.length} aplikasi',
                          if (scan.unreadApps > 0)
                            '${scan.unreadApps} tidak terbaca',
                        ].join(', ')
                      : 'Belum terukur',
                  value: scan?.cacheMeasured ?? false
                      ? formatBytes(model.cacheBytes)
                      : '–',
                  onTap: scan == null ? null : onDetails,
                ),
                LinkRow(
                  leading: Icon(
                    model.cacheOnly ? Icons.lock_outline : Icons.lock_open,
                    color: model.cacheOnly ? Neon.cyan : Neon.orange,
                  ),
                  title: 'Mode ${modeName(model.mode)}',
                  detail: model.cacheOnly
                      ? 'File lain tidak bisa dihapus'
                      : _filesDetail(),
                  value: model.cacheOnly || !(scan?.filesMeasured ?? false)
                      ? ''
                      : formatBytes(model.filesBytes),
                  onTap: onMode,
                ),
                _historyRow(),
              ],
            ),
          ),
        ),
      ],
    );
    // Tombol selalu terlihat; hanya barisnya yang bergulir di layar kecil.
    return Column(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
              child: rows,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: _buttons(),
        ),
      ],
    );
  }

  Widget _historyRow() {
    final entries = model.history?.entries ?? const [];
    final last = entries.isEmpty ? null : entries.first;
    return LinkRow(
      leading: const Icon(Icons.history, color: Neon.blue),
      title: 'Riwayat',
      detail: last == null
          ? 'Belum ada'
          : [
              formatMoment(last.startedMs),
              if (last.interrupted) 'terputus',
            ].join(', '),
      value: last == null || last.shownBytes == 0
          ? ''
          : formatBytes(last.shownBytes),
      onTap: onHistory,
    );
  }

  Widget _buttons() => Row(
    children: [
      Expanded(
        child: NeonButton(
          label: 'Pindai dulu',
          color: Neon.blue,
          compact: true,
          onPressed: model.scanning ? null : onScan,
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: NeonButton(
          label: 'Bersihkan',
          compact: true,
          onPressed: model.scan == null || model.scanning ? null : onClean,
        ),
      ),
    ],
  );

  String _filesDetail() {
    final scan = model.scan;
    if (scan == null || !scan.filesMeasured) return 'File sisa belum terukur';
    if (scan.files.isEmpty) return 'Tidak ada file sisa';
    final chosen = model.selectedPaths.length;
    return chosen == 0
        ? '${scan.files.length} file sisa, belum dipilih'
        : '$chosen dari ${scan.files.length} file sisa dipilih';
  }
}
