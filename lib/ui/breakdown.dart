import 'dart:math' as math;

import '../data/cleaner_repository.dart';

const _storageRoot = '/storage/emulated/0/';

/// Keterangan kategori file sisa: judul dan penjelasan singkat.
const kindLabels = {
  JunkKind.apk: (
    'File APK di Download',
    'Pemasang aplikasi, aman dihapus setelah terpasang',
  ),
  JunkKind.logTemp: ('Log dan file sementara', 'Berumur lebih dari satu hari'),
  JunkKind.orphan: (
    'Folder aplikasi terhapus',
    'Data sisa dari aplikasi yang sudah tidak ada',
  ),
};

String shortPath(String path) =>
    path.startsWith(_storageRoot) ? path.substring(_storageRoot.length) : path;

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
    final parent = file.kind == JunkKind.orphan
        ? file.path
        : file.path.substring(0, file.path.lastIndexOf('/'));
    folders.putIfAbsent(parent, () => []).add(file);
  }
  return [
    for (final MapEntry(:key, :value) in folders.entries)
      FolderGroup(key, value..sort((a, b) => b.bytes.compareTo(a.bytes))),
  ]..sort((a, b) => b.bytes.compareTo(a.bytes));
}

/// Satu baris perbandingan sebelum dan sesudah pembersihan.
class Change {
  const Change({
    required this.title,
    required this.before,
    required this.after,
    this.detail,
    this.packageName,
    this.children = const [],
  });

  final String title;
  final String? detail;

  /// Hanya untuk baris aplikasi.
  final String? packageName;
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
        before: kind.beforeBytes,
        after: kind.afterBytes,
        children: [
          for (final folder in kind.folders)
            _folderChange(folder, shortPath(folder.path)),
        ]..sort(_byFreed),
      ),
  ];
  final large = changes.where((c) => c.largest >= smallChange).toList()
    ..sort(_byFreed);
  final small = changes.where((c) => c.largest < smallChange).toList();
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
