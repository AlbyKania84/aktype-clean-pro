import 'package:flutter/foundation.dart';

import '../../data/cleaner_repository.dart';

/// Pilihan salinan yang akan dihapus. Satu salinan tiap kelompok selalu tersisa;
/// sisi Android memeriksanya lagi.
class DuplicateSelection extends ChangeNotifier {
  List<DuplicateGroup> _groups = const [];
  final Map<String, int> _chosen = {};

  List<DuplicateGroup> get groups => _groups;
  set groups(List<DuplicateGroup> value) {
    _groups = value;
    _chosen.clear();
    notifyListeners();
  }

  List<String> get paths => _chosen.keys.toList();
  int get count => _chosen.length;
  int get bytes => _chosen.values.fold(0, (sum, bytes) => sum + bytes);
  bool isChosen(DuplicateCopy copy) => _chosen.containsKey(copy.path);

  /// Salah bila ini salinan terakhir yang belum dipilih.
  bool toggle(DuplicateGroup group, DuplicateCopy copy) {
    if (_chosen.remove(copy.path) == null) {
      final left = group.copies.where((other) => !isChosen(other)).length;
      if (left <= 1) return false;
      _chosen[copy.path] = group.bytes;
    }
    notifyListeners();
    return true;
  }

  void clear() {
    _chosen.clear();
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
