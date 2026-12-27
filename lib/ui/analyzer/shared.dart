import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../../util/format.dart';
import '../theme.dart';
import '../widgets.dart';
import 'category_style.dart';

/// Pekerjaan yang sedang berjalan. [value] null bila totalnya memang belum
/// diketahui.
class WorkingView extends StatelessWidget {
  const WorkingView({
    required this.title,
    required this.detail,
    required this.value,
    required this.onCancel,
    super.key,
  });

  final String title;
  final String detail;
  final double? value;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: text.titleLarge, textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text(detail, style: text.bodyMedium, textAlign: TextAlign.center),
          const SizedBox(height: 20),
          LinearProgressIndicator(
            value: value,
            color: Neon.cyan,
            backgroundColor: Neon.line,
            borderRadius: BorderRadius.circular(3),
          ),
          const SizedBox(height: 28),
          NeonButton(label: 'Batalkan', color: Neon.blue, onPressed: onCancel),
        ],
      ),
    );
  }
}

/// Bar bawah setelah ada file yang dipilih.
class SelectionBar extends StatelessWidget {
  const SelectionBar({
    required this.files,
    required this.bytes,
    required this.busyLabel,
    required this.cacheOnly,
    required this.onClear,
    required this.onMode,
    required this.onReview,
    super.key,
  });

  final int files;
  final int bytes;

  /// Null bila tidak sedang bekerja.
  final String? busyLabel;
  final bool cacheOnly;
  final VoidCallback onClear;
  final VoidCallback onMode;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final busy = busyLabel != null;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Neon.surface,
        border: Border(top: BorderSide(color: Neon.line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${countFiles(files)} dipilih, ${formatBytes(bytes)}',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                  ),
                  TextButton(
                    onPressed: busy ? null : onClear,
                    child: const Text('Batal pilih'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              if (cacheOnly) ...[
                ModeNotice(onMode: onMode),
                const SizedBox(height: 10),
              ],
              NeonButton(
                label: busyLabel ?? 'Tinjau penghapusan',
                onPressed: busy || cacheOnly ? null : onReview,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Memilih semua yang sedang ditampilkan, atau membatalkannya.
class SelectAllRow extends StatelessWidget {
  const SelectAllRow({
    required this.detail,
    required this.all,
    required this.onTap,
    super.key,
  });

  /// Jumlah dan ukuran yang akan terpilih.
  final String detail;

  /// Benar bila semuanya sudah terpilih.
  final bool all;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      container: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
            child: Row(
              children: [
                Icon(all ? Icons.deselect : Icons.select_all, color: Neon.cyan),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        all ? 'Batal pilih semua' : 'Pilih semua',
                        style: text.bodyLarge?.copyWith(color: Neon.cyan),
                      ),
                      Text(detail, style: text.bodyMedium),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String readOnlyText(StorageVolumeInfo volume) =>
    '${volume.label} hanya bisa dibaca, jadi file di dalamnya tidak bisa '
    'dihapus.';

class ModeNotice extends StatelessWidget {
  const ModeNotice({required this.onMode, super.key});
  final VoidCallback onMode;

  @override
  Widget build(BuildContext context) => Notice(
    text: 'Mode Hanya cache: file hanya bisa dilihat.',
    action: 'Ubah mode',
    onTap: onMode,
  );
}
