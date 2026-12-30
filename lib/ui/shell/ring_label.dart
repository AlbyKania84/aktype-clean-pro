import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../../util/format.dart';
import '../cleaner_view_model.dart';
import '../theme.dart';

/// Tulisan di tengah cincin untuk Beranda, Proses, dan Hasil.
class RingLabel extends StatelessWidget {
  const RingLabel({
    required this.model,
    required this.width,
    this.hint = '',
    this.asked = false,
    super.key,
  });

  final CleanerViewModel model;
  final double width;

  /// Petunjuk menahan Inti, hanya di Beranda.
  final String hint;

  /// Petunjuknya jawaban atas ketukan, jadi ditonjolkan dan dibacakan.
  final bool asked;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final (:prefix, :bytes, :caption) = _content();
    final counted = model.stage == Stage.scanning ? model.appProgress : null;
    final size = counted != null
        ? (value: '${counted.done}', unit: '/${counted.total}')
        : (bytes == null ? null : splitBytes(bytes));
    return Semantics(
      liveRegion: true,
      container: true,
      child: SizedBox(
        width: width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    size == null ? '–' : '$prefix${size.value}',
                    style: text.displayLarge,
                  ),
                  if (size != null) ...[
                    const SizedBox(width: 6),
                    Text(size.unit, style: text.titleLarge),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(caption, style: text.bodyMedium, textAlign: TextAlign.center),
            if (model.stage == Stage.home) ...[
              const SizedBox(height: 4),
              ExcludeSemantics(
                excluding: !asked,
                child: Text(
                  hint,
                  style: text.bodyMedium?.copyWith(
                    fontSize: 13,
                    color: asked ? Neon.cyan : Neon.text,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  ({String prefix, int? bytes, String caption}) _content() {
    switch (model.stage) {
      case Stage.result:
        final freed = model.freedBytes;
        if (freed <= 0) {
          return (prefix: '', bytes: 0, caption: 'ruang tidak bertambah');
        }
        return (
          prefix: '+',
          bytes: freed,
          caption: model.succeeded
              ? 'ruang kosong bertambah'
              : 'bertambah, tapi ada yang gagal',
        );
      case Stage.working:
        // Angka hanya muncul bila ruang kosongnya memang sudah diukur.
        final freed = model.result != null
            ? model.freedBytes
            : model.progress?.freedBytes;
        return (
          prefix: (freed ?? 0) > 0 ? '+' : '',
          bytes: freed,
          caption: model.result != null
              ? 'selesai'
              : _phase(model.progress, waiting: 'menyiapkan'),
        );
      case Stage.scanning:
        return (prefix: '', bytes: null, caption: _scanPhase(model.progress));
      case Stage.home:
        if (model.scanning) {
          return (
            prefix: '',
            bytes: model.selectionMeasured ? model.selectedBytes : null,
            caption: _phase(model.progress),
          );
        }
        if (!model.selectionMeasured) {
          return (prefix: '', bytes: null, caption: 'belum terukur');
        }
        return (
          prefix: '',
          bytes: model.selectedBytes,
          caption: model.nothingToClean
              ? (model.includeCache
                    ? 'cache sudah bersih'
                    : 'belum ada yang dipilih')
              : model.needsPath
              ? 'perlu izin dulu'
              : model.cacheOnly
              ? 'cache siap dihapus'
              : 'bisa dibersihkan',
        );
    }
  }

  static String _scanPhase(WorkProgress? progress) => switch (progress?.phase) {
    WorkPhase.scanFiles => 'mencari file sisa',
    WorkPhase.readFolders => 'membaca folder cache',
    WorkPhase.scanApps => 'aplikasi terpindai',
    _ => 'memindai',
  };

  static String _phase(WorkProgress? progress, {String waiting = 'memindai'}) {
    if (progress == null) return waiting;
    final count = progress.total > 0
        ? ' ${progress.done}/${progress.total}'
        : '';
    return switch (progress.phase) {
      WorkPhase.scanApps => 'memindai aplikasi$count',
      WorkPhase.scanFiles => 'mencari file sisa',
      WorkPhase.readFolders => 'membaca folder cache',
      WorkPhase.trimCache => 'menghapus cache',
      WorkPhase.deleteFiles => 'menghapus file$count',
      WorkPhase.measure => 'mengukur cache$count',
    };
  }
}
