import 'package:material_ui/material_ui.dart';

import '../../util/format.dart';
import '../cleaner_view_model.dart';
import '../theme.dart';
import '../widgets.dart';

class HomePanel extends StatelessWidget {
  const HomePanel({
    required this.model,
    required this.onDetails,
    required this.onPermissions,
    required this.onClean,
    required this.onScan,
    required this.onAnalyze,
    super.key,
  });

  final CleanerViewModel model;
  final VoidCallback onDetails;
  final VoidCallback onPermissions;
  final VoidCallback onClean;
  final VoidCallback onScan;
  final VoidCallback onAnalyze;

  @override
  Widget build(BuildContext context) {
    final scan = model.scan;
    final storage = scan?.storage;
    final error = model.error;
    return Column(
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
        LinkRow(
          title: 'Cache aplikasi',
          detail: scan?.cacheMeasured ?? false
              ? '${scan!.apps.length} aplikasi'
              : 'Belum terukur',
          value: scan?.cacheMeasured ?? false
              ? formatBytes(model.cacheBytes)
              : '–',
          onTap: scan == null ? null : onDetails,
        ),
        LinkRow(
          title: 'File sisa',
          detail: _filesDetail(),
          value: scan?.filesMeasured ?? false
              ? formatBytes(model.filesBytes)
              : '–',
          onTap: scan == null ? null : onDetails,
        ),
        LinkRow(
          title: 'Analisis penyimpanan',
          detail: storage == null
              ? 'Telusuri folder dan file'
              : '${formatBytes(storage.freeBytes)} kosong dari '
                    '${formatBytes(storage.totalBytes)}',
          value: '',
          onTap: onAnalyze,
        ),
        const SizedBox(height: 12),
        NeonButton(
          label: _buttonLabel(),
          onPressed: scan == null || model.scanning ? null : onClean,
        ),
        const SizedBox(height: 12),
        NeonButton(
          label: 'Pindai dulu',
          color: Neon.blue,
          onPressed: model.scanning ? null : onScan,
        ),
      ],
    );
  }

  String _filesDetail() {
    final scan = model.scan;
    if (scan == null || !scan.filesMeasured) return 'Belum terukur';
    if (scan.files.isEmpty) return 'Tidak ada';
    final chosen = model.selectedPaths.length;
    return chosen == 0
        ? '${scan.files.length} ditemukan, belum dipilih'
        : '$chosen dari ${scan.files.length} dipilih';
  }

  String _buttonLabel() {
    if (!model.reviewed) return 'Tinjau dan bersihkan';
    final bytes = model.selectedBytes;
    return bytes > 0 ? 'Bersihkan ${formatBytes(bytes)}' : 'Bersihkan';
  }
}
