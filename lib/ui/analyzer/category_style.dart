import 'dart:ui';

import '../../data/cleaner_repository.dart';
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

const storageRoot = '/storage/emulated/0';

/// Lokasi yang enak dibaca, tanpa awalan teknis Android.
String shortPath(String path) {
  final inside = path.startsWith(storageRoot)
      ? path.substring(storageRoot.length)
      : path;
  final trimmed = inside.startsWith('/') ? inside.substring(1) : inside;
  return trimmed.isEmpty ? 'Penyimpanan' : trimmed;
}

String countFiles(int count) => '${groupDigits(count)} file';

String groupDigits(int value) => value.toString().replaceAllMapped(
  RegExp(r'(?<=\d)(?=(\d{3})+$)'),
  (_) => '.',
);
