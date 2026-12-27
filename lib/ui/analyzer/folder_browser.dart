import 'package:flutter/foundation.dart';

import '../../data/cleaner_repository.dart';
import 'category_style.dart';

enum ItemOrder { size, date }

/// Penelusuran satu kategori, semua folder, atau daftar file terbesar.
class FolderBrowser extends ChangeNotifier {
  FolderBrowser(
    this.repository, {
    required this.volume,
    this.category,
    this.largestOnly = false,
    String? start,
  }) : _start = start ?? volume.root,
       path = start ?? volume.root;

  static const largestLimit = 200;

  final CleanerRepository repository;

  /// Semua penelusuran dan penghapusan tetap di dalam volume ini.
  final StorageVolumeInfo volume;
  final StorageCategory? category;
  final bool largestOnly;
  final String _start;

  String path;
  ItemOrder order = ItemOrder.size;
  List<StorageItem>? items;
  String? error;
  int _request = 0;
  bool _disposed = false;

  /// Pilihan bertahan saat berpindah folder. Tidak pernah terisi otomatis.
  final Map<String, StorageItem> selected = {};

  int get selectedBytes => selected.values.fold(0, (sum, i) => sum + i.bytes);
  int get selectedFiles =>
      selected.values.fold(0, (sum, i) => sum + i.fileCount);
  int get largest => (items ?? const <StorageItem>[]).fold(
    0,
    (most, item) => item.bytes > most ? item.bytes : most,
  );
  bool get atStart => largestOnly || path == _start;

  /// Jejak lokasi dari awal penelusuran sampai folder sekarang.
  List<({String name, String path})> get trail {
    final crumbs = [
      (
        name: _start != volume.root
            ? shortPath(_start)
            : volume.kind == VolumeKind.internal
            ? 'Penyimpanan'
            : volume.label,
        path: _start,
      ),
    ];
    if (path == _start) return crumbs;
    var at = _start;
    for (final name in path.substring(_start.length + 1).split('/')) {
      at = '$at/$name';
      crumbs.add((name: name, path: at));
    }
    return crumbs;
  }

  Future<void> open(String target) async {
    final request = ++_request;
    path = target;
    items = null;
    error = null;
    _notify();
    try {
      final found = largestOnly
          ? await repository.largestFiles(volume.root, largestLimit)
          : await repository.listFolder(target, category);
      if (request != _request) return;
      items = found;
      _sort();
    } on CleanerException catch (e) {
      if (request != _request) return;
      error = e.message;
    }
    _notify();
  }

  Future<void> up() => open(path.substring(0, path.lastIndexOf('/')));

  void setOrder(ItemOrder value) {
    order = value;
    _sort();
    _notify();
  }

  void _sort() => items = items == null
      ? null
      : ([...items!]..sort(
          (a, b) => switch (order) {
            ItemOrder.size => b.bytes.compareTo(a.bytes),
            ItemOrder.date => b.modifiedMs.compareTo(a.modifiedMs),
          },
        ));

  /// Benar bila item ini ikut terpilih lewat foldernya.
  bool coveredByFolder(StorageItem item) =>
      selected.keys.any((path) => item.path.startsWith('$path/'));

  bool isSelected(StorageItem item) =>
      selected.containsKey(item.path) || coveredByFolder(item);

  void toggle(StorageItem item) {
    if (!item.selectable || coveredByFolder(item)) return;
    selected.containsKey(item.path) ? _drop(item) : _take(item);
    _notify();
  }

  /// Yang tampil di folder ini dan boleh dipilih langsung.
  List<StorageItem> get choices => [
    for (final item in items ?? const <StorageItem>[])
      if (item.selectable && !coveredByFolder(item)) item,
  ];

  bool get allSelected =>
      choices.isNotEmpty && choices.every((i) => selected.containsKey(i.path));

  void toggleAll() {
    if (allSelected) {
      choices.forEach(_drop);
    } else {
      choices.where((i) => !selected.containsKey(i.path)).forEach(_take);
    }
    _notify();
  }

  void _drop(StorageItem item) => selected.remove(item.path);

  /// Isi folder sudah termasuk, supaya jumlahnya tidak terhitung dua kali.
  void _take(StorageItem item) {
    selected.removeWhere((path, _) => path.startsWith('${item.path}/'));
    selected[item.path] = item;
  }

  void clearSelection() {
    selected.clear();
    _notify();
  }

  Future<DeletePlan> plan() =>
      repository.planDelete(selected.keys.toList(), category);

  Future<DeleteReport> delete(DeletePlan plan) => repository.runDelete(plan.id);

  /// Setelah analisis ulang, folder yang sekarang bisa saja sudah tidak ada.
  Future<void> reload() async {
    selected.clear();
    await open(path);
    while (error != null && !atStart) {
      await up();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
