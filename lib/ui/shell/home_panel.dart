import 'package:material_ui/material_ui.dart';

import '../../util/format.dart';
import '../cleaner_view_model.dart';
import '../theme.dart';
import '../widgets.dart';
import 'feature_grid.dart';

/// Isi Beranda di bawah cincin: ringkasan cache, dua tombol, lalu semua fitur.
class HomePanel extends StatelessWidget {
  const HomePanel({
    required this.model,
    required this.features,
    required this.onDetails,
    required this.onPermissions,
    required this.onClean,
    required this.onScan,
    super.key,
  });

  final CleanerViewModel model;
  final List<Feature> features;
  final VoidCallback onDetails;
  final VoidCallback onPermissions;
  final VoidCallback onClean;
  final VoidCallback onScan;

  /// Perkiraan tinggi bagian di atas grid, termasuk sedikit grid yang mengintip.
  /// Cincin mengecil di layar pendek supaya bagian ini tetap terlihat utuh.
  static double reservedHeight(CleanerViewModel model, double textScale) =>
      125 + 100 * textScale + (_hasNotice(model) ? 36 + 62 * textScale : 0);

  static bool _hasNotice(CleanerViewModel model) =>
      model.error != null ||
      (model.permissions != null && !model.permissionsComplete);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_hasNotice(model)) ...[
          if (model.error case final error?)
            Notice(text: 'Gagal: $error')
          else
            Notice(
              text: 'Beberapa izin belum aktif, jadi hasilnya belum lengkap.',
              action: 'Atur izin',
              onTap: onPermissions,
            ),
          const SizedBox(height: 8),
        ],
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
            child: _cacheRow(),
          ),
        ),
        const SizedBox(height: 14),
        _buttons(),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: Text(
                'Semua fitur',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const ExcludeSemantics(
              child: Icon(Icons.keyboard_arrow_down, color: Neon.textSoft),
            ),
          ],
        ),
        const SizedBox(height: 10),
        FeatureGrid(features: features),
      ],
    ),
  );

  Widget _cacheRow() {
    final scan = model.scan;
    final measured = scan?.cacheMeasured ?? false;
    final chosen = model.selectedPaths.length;
    return LinkRow(
      leading: const Icon(
        Icons.cleaning_services_outlined,
        color: Neon.magenta,
      ),
      title: 'Cache aplikasi',
      detail: [
        measured ? '${scan!.apps.length} aplikasi' : 'Belum terukur',
        if (measured && scan!.unreadApps > 0)
          '${scan.unreadApps} tidak terbaca',
        // Tombol Bersihkan ikut menghapusnya, jadi harus terlihat di sini.
        if (chosen > 0) 'dan $chosen file sisa yang dipilih',
      ].join(', '),
      value: measured ? formatBytes(model.cacheBytes) : '–',
      onTap: scan == null ? null : onDetails,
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
}
