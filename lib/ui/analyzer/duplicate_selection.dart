import 'package:flutter/foundation.dart';

import '../../data/cleaner_repository.dart';

/// Pilihan salinan yang akan dihapus. Satu salinan tiap kelompok tersisa, kecuali
/// kelompok yang disetujui lewat [takeAll]; sisi Android memeriksanya lagi.
class DuplicateSelection extends ChangeNotifier {
  List<DuplicateGroup> _groups = const [];
  final Map<String, int> _chosen = {};

  /// Kelompok yang boleh habis, dikenali dari salinan pertamanya.
  final Set<String> _emptied = {};

  List<DuplicateGroup> get groups => _groups;
  set groups(List<DuplicateGroup> value) {
    _groups = value;
    _chosen.clear();
    _emptied.clear();
    notifyListeners();
  }

  List<String> get paths => _chosen.keys.toList();
  int get count => _chosen.length;
  int get bytes => _chosen.values.fold(0, (sum, bytes) => sum + bytes);
  List<String> get emptied => _emptied.toList();
  bool isEmptied(DuplicateGroup group) =>
      _emptied.contains(group.copies.first.path);
  bool isChosen(DuplicateCopy copy) => _chosen.containsKey(copy.path);

  /// Salah bila ini salinan terakhir yang belum dipilih.
  bool toggle(DuplicateGroup group, DuplicateCopy copy) {
    if (_chosen.remove(copy.path) == null) {
      final left = group.copies.where((other) => !isChosen(other)).length;
      if (left <= 1) return false;
      _chosen[copy.path] = group.bytes;
    } else {
      _emptied.remove(group.copies.first.path);
    }
    notifyListeners();
    return true;
  }

  /// Hanya setelah pengguna menyetujui kelompok ini dihapus tanpa sisa.
  void takeAll(DuplicateGroup group) {
    for (final copy in group.copies) {
      _chosen[copy.path] = group.bytes;
    }
    _emptied.add(group.copies.first.path);
    notifyListeners();
  }

  /// Semua salinan kecuali satu di tiap kelompok. Yang tidak boleh dihapus
  /// menjadi salinan yang disimpan.
  Map<String, int> spare(bool Function(DuplicateCopy) mayDelete) {
    final found = <String, int>{};
    for (final group in _groups) {
      final kept = _kept(group, mayDelete);
      for (final copy in group.copies) {
        if (copy != kept && mayDelete(copy)) found[copy.path] = group.bytes;
      }
    }
    return found;
  }

  static DuplicateCopy _kept(
    DuplicateGroup group,
    bool Function(DuplicateCopy) mayDelete,
  ) =>
      group.copies.where((copy) => !mayDelete(copy)).firstOrNull ??
      keepSuggestion(group)?.copy ??
      group.copies.first;

  /// Benar bila tiap kelompok tinggal menyisakan satu atau kurang.
  bool allSpare(bool Function(DuplicateCopy) mayDelete) => _groups.every((g) {
    final left = g.copies.where((copy) => !isChosen(copy));
    return left.length <= 1 || !left.any(mayDelete);
  });

  void chooseSpare(bool Function(DuplicateCopy) mayDelete) {
    _emptied.clear();
    _chosen
      ..clear()
      ..addAll(spare(mayDelete));
    notifyListeners();
  }

  void clear() {
    _chosen.clear();
    _emptied.clear();
    notifyListeners();
  }
}

/// Saran salinan yang disimpan beserta alasannya, atau null bila tidak ada
/// alasan yang jelas. Hanya teks; tidak pernah memilih apa pun.
({DuplicateCopy copy, String reason})? keepSuggestion(DuplicateGroup group) {
  final camera = [
    for (final copy in group.copies)
      if (copy.path.contains('/DCIM/')) copy,
  ];
  if (camera.length == 1) {
    return (copy: camera.single, reason: 'ada di folder kamera');
  }
  final byAge = [...group.copies]
    ..sort((a, b) => a.modifiedMs.compareTo(b.modifiedMs));
  const minute = 60 * 1000;
  return byAge.length > 1 && byAge[1].modifiedMs - byAge[0].modifiedMs >= minute
      ? (copy: byAge.first, reason: 'tanggalnya paling lama')
      : null;
}
