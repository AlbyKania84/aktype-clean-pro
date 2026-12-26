import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../../util/format.dart';
import '../theme.dart';
import 'category_style.dart';
import 'storage_bar.dart';

/// Pilihan memori internal, kartu SD, atau USB. Kapasitas tiap penyimpanan
/// berdiri sendiri dan tidak pernah dijumlahkan.
class VolumePicker extends StatelessWidget {
  const VolumePicker({
    required this.volumes,
    required this.selected,
    required this.onSelect,
    super.key,
  });

  final List<StorageVolumeInfo> volumes;
  final String? selected;

  /// Null selama analisis berjalan.
  final ValueChanged<StorageVolumeInfo>? onSelect;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final volume in volumes)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _tile(context, volume),
        ),
    ],
  );

  Widget _tile(BuildContext context, StorageVolumeInfo volume) {
    final text = Theme.of(context).textTheme;
    final chosen = volume.root == selected;
    final used = volume.totalBytes - volume.freeBytes;
    return Semantics(
      selected: chosen,
      button: true,
      child: Material(
        color: Neon.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: chosen ? Neon.cyan : Neon.line,
            width: chosen ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onSelect == null || chosen ? null : () => onSelect!(volume),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(
                  volume.kind.icon,
                  color: chosen ? Neon.cyan : Neon.textSoft,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(volume.label, style: text.titleMedium),
                      Text(
                        [
                          '${formatBytes(used)} terpakai dari '
                              '${formatBytes(volume.totalBytes)}',
                          '${formatBytes(volume.freeBytes)} kosong',
                          if (volume.readOnly) 'Hanya bisa dibaca',
                        ].join('\n'),
                        style: text.bodyMedium,
                      ),
                      const SizedBox(height: 10),
                      StorageBar(
                        height: 10,
                        segments: [
                          (
                            label: 'Terpakai',
                            bytes: used,
                            color: chosen ? Neon.cyan : systemColor,
                          ),
                          (
                            label: 'Kosong',
                            bytes: volume.freeBytes,
                            color: freeColor,
                          ),
                        ],
                      ),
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
