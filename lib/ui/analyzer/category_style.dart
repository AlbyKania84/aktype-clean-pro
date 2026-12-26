import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../../util/format.dart';
import '../theme.dart';

const systemColor = Color(0xFF6F7FA3);
const freeColor = Neon.line;

extension CategoryStyle on StorageCategory {
  String get label => switch (this) {
    StorageCategory.apps => 'Aplikasi',
    StorageCategory.photos => 'Foto',
    StorageCategory.videos => 'Video',
    StorageCategory.audio => 'Audio',
    StorageCategory.documents => 'Dokumen',
    StorageCategory.downloads => 'Unduhan',
    StorageCategory.other => 'File lain',
  };

  Color get color => switch (this) {
    StorageCategory.apps => Neon.magenta,
    StorageCategory.photos => Neon.cyan,
    StorageCategory.videos => Neon.blue,
    StorageCategory.audio => Neon.orange,
    StorageCategory.documents => Neon.violet,
    StorageCategory.downloads => const Color(0xFFD4F53C),
    StorageCategory.other => const Color(0xFFF3C9DC),
  };
}

extension VolumeStyle on VolumeKind {
  IconData get icon => switch (this) {
    VolumeKind.internal => Icons.smartphone_outlined,
    VolumeKind.sdCard => Icons.sd_card_outlined,
    VolumeKind.usb => Icons.usb_outlined,
    VolumeKind.other => Icons.storage_outlined,
  };
}

/// Awalan memori internal atau kartu; hanya untuk tampilan.
final _root = RegExp(r'^/storage/(emulated/\d+|[^/]+)(/|$)');

/// Lokasi yang enak dibaca, tanpa awalan teknis Android.
String shortPath(String path) {
  final inside = path.replaceFirst(_root, '');
  return inside.isEmpty ? 'Penyimpanan' : inside;
}

/// Lokasi beserta volumenya. [volume] null berarti memori internal.
String placedPath(String path, String? volume) =>
    volume == null ? shortPath(path) : '$volume: ${shortPath(path)}';

String spaceText(SpaceChange space) =>
    'Ruang kosong ${space.volume == null ? '' : '${space.volume} '}'
    '${formatMegabytes(space.before)} menjadi ${formatMegabytes(space.after)}';

StorageVolumeInfo? volumeOf(List<StorageVolumeInfo> volumes, String path) {
  for (final volume in volumes) {
    if (path.startsWith('${volume.root}/')) return volume;
  }
  return null;
}

String countFiles(int count) => '${groupDigits(count)} file';

String groupDigits(int value) => value.toString().replaceAllMapped(
  RegExp(r'(?<=\d)(?=(\d{3})+$)'),
  (_) => '.',
);
