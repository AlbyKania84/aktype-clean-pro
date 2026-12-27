import 'dart:math' as math;

import '../data/cleaner_repository.dart';

const _storageRoot = '/storage/emulated/0/';

/// Keterangan kategori file sisa: judul dan penjelasan singkat.
const kindLabels = {
  JunkKind.apk: (
    'Sisa pemasangan (APK)',
    'Hanya APK di folder Download memori internal',
  ),
  JunkKind.orphan: (
    'Sisa aplikasi yang dicopot',
    'Folder data yang aplikasinya sudah tidak ada',
  ),
  JunkKind.orphanMedia: (
    'Sisa di Android/media',
    'Dari aplikasi yang dicopot. Bisa berisi foto atau video pribadi, '
        'periksa dulu.',
  ),
  JunkKind.logTemp: ('Log dan file sementara', 'Berumur lebih dari satu hari'),
  JunkKind.emptyFolder: (
    'Folder kosong',
    'Merapikan saja, hampir tidak menambah ruang',
  ),
};

/// Sisa yang berdiri sendiri, tidak dikelompokkan menurut folder induknya.
bool standsAlone(JunkKind kind) =>
    kind != JunkKind.apk && kind != JunkKind.logTemp;

String shortPath(String path) => '$path/' == _storageRoot
    ? 'Memori internal'
    : path.startsWith(_storageRoot)
    ? path.substring(_storageRoot.length)
    : path;

/// Foto, video, dan audio di folder sisa, atau susunan folder kosong.
String? innerText(JunkFile file) => switch (file.innerCount) {
  null || 0 => null,
  1 when file.kind == JunkKind.emptyFolder => null,
  final count when file.kind == JunkKind.emptyFolder =>
    '$count folder bersarang',
  final count => '$count foto, video, atau audio',
};

/// Nama folder cache. Path khusus dari sisi Android diterjemahkan di sini.
String folderTitle(String path) {
  if (path.endsWith('/cache')) return 'File langsung di folder cache';
  if (path.endsWith('/*')) return 'Folder kecil lainnya';
  return path.split('/').last;
}

class FolderGroup {
  FolderGroup(this.path, this.files)
    : bytes = files.fold(0, (sum, file) => sum + file.bytes);

  final String path;
  final List<JunkFile> files;
  final int bytes;
}

/// Mengelompokkan file sisa menurut foldernya, terbesar lebih dulu.
List<FolderGroup> groupByFolder(Iterable<JunkFile> files) {
  final folders = <String, List<JunkFile>>{};
  for (final file in files) {
    final parent = standsAlone(file.kind)
        ? file.path
        : file.path.substring(0, file.path.lastIndexOf('/'));
    folders.putIfAbsent(parent, () => []).add(file);
  }
  return [
    for (final MapEntry(:key, :value) in folders.entries)
      FolderGroup(key, value..sort((a, b) => b.bytes.compareTo(a.bytes))),
  ]..sort(
    (a, b) => a.bytes == b.bytes
        ? a.path.compareTo(b.path)
        : b.bytes.compareTo(a.bytes),
  );
}

/// Satu baris perbandingan sebelum dan sesudah pembersihan.
class Change {
  const Change({
    required this.title,
    required this.before,
    required this.after,
    this.detail,
    this.packageName,
    this.outcome,
    this.children = const [],
  });

  final String title;
  final String? detail;

  /// Hanya untuk baris aplikasi.
  final String? packageName;

  /// Pengganti ukuran untuk yang dihitung per folder, misalnya "3 dihapus".
  final String? outcome;
  final int before;
  final int after;
  final List<Change> children;

  int get freed => math.max(0, before - after);
  int get largest => math.max(before, after);
}

int _byFreed(Change a, Change b) => a.freed != b.freed
    ? b.freed.compareTo(a.freed)
    : b.largest.compareTo(a.largest);

/// Aplikasi yang lebih kecil dari ini digabung menjadi satu baris.
const smallChange = 1000 * 1000;

List<Change> changesOf(CleanResult result) {
  final changes = [
    for (final app in result.apps)
      Change(
        title: app.label,
        packageName: app.packageName,
        before: app.beforeBytes,
        after: app.afterBytes,
        children: [
          Change(
            title: 'Cache internal',
            detail: 'Isinya tidak bisa dibaca tanpa root',
            before: app.internalBefore,
            after: app.internalAfter,
          ),
          for (final folder in app.folders)
            _folderChange(folder, folderTitle(folder.path)),
        ].where((child) => child.largest > 0).toList()..sort(_byFreed),
      ),
    for (final kind in result.kinds)
      Change(
        title: kindLabels[kind.kind]!.$1,
        detail: kind.kind == JunkKind.emptyFolder
            ? kindLabels[kind.kind]!.$2
            : null,
        outcome: kind.kind == JunkKind.emptyFolder
            ? '${_removed(kind.folders)} dihapus'
            : null,
        before: kind.beforeBytes,
        after: kind.afterBytes,
        children: [
          for (final folder in kind.folders)
            kind.kind == JunkKind.emptyFolder
                ? Change(
                    title: shortPath(folder.path),
                    detail:
                        '${folder.beforeFiles} folder kosong, '
                        'tersisa ${folder.afterFiles}',
                    outcome: '${_removed([folder])} dihapus',
                    before: 0,
                    after: 0,
                  )
                : _folderChange(folder, shortPath(folder.path)),
        ]..sort(_byFreed),
      ),
  ];
  final large = changes.where((c) => c.largest >= smallChange).toList()
    ..sort(_byFreed);
  large.addAll(changes.where((c) => c.outcome != null));
  final small = changes
      .where((c) => c.largest < smallChange && c.outcome == null)
      .toList();
  if (small.isEmpty) return large;
  return [
    ...large,
    Change(
      title: '${small.length} lainnya di bawah 1 MB',
      before: small.fold(0, (sum, c) => sum + c.before),
      after: small.fold(0, (sum, c) => sum + c.after),
    ),
  ];
}

int _removed(List<FolderChange> folders) =>
    folders.fold(0, (sum, f) => sum + f.beforeFiles - f.afterFiles);

Change _folderChange(FolderChange folder, String title) => Change(
  title: title,
  detail: '${folder.beforeFiles} file, tersisa ${folder.afterFiles}',
  before: folder.beforeBytes,
  after: folder.afterBytes,
);

int freedByItems(List<Change> changes) =>
    changes.fold(0, (sum, change) => sum + change.freed);

/// Benar bila jumlah per baris cukup jauh dari kenaikan ruang kosong.
bool totalsDiffer(int byItems, int bySpace) =>
    (byItems - bySpace).abs() > math.max(5 * smallChange, byItems ~/ 50);
