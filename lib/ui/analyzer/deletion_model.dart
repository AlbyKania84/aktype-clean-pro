import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../data/cleaner_repository.dart';

enum RowState { waiting, flying, failed }

/// Satu file di layar Menghapus file.
class DeletionRow {
  DeletionRow(this.file, this.seed);
  final PlannedFile file;
  final int seed;
  RowState state = RowState.waiting;
  String? reason;

  /// Saat partikelnya mulai berangkat, menurut jam [DeletionModel.clock].
  double start = 0;
}

/// Keadaan satu penghapusan. Semua isinya mengikuti hasil dari Android; jam di
/// sini hanya menggerakkan file yang sudah benar-benar hilang.
class DeletionModel extends ChangeNotifier {
  DeletionModel(this.plan, Stream<DeleteProgress> progress)
    : rows = [
        for (final (index, file) in plan.largest.indexed)
          DeletionRow(file, index),
      ] {
    _events = progress.listen(_apply);
  }

  /// Lama satu baris memudar, dan lama partikelnya sampai ke cincin.
  static const fadeTime = 0.5;
  static const flightTime = 1.35;
  static const _gap = 0.12;

  /// Batas sisa animasi setelah penghapusannya sendiri selesai.
  static const _wrapUp = 0.9;

  final DeletePlan plan;
  final List<DeletionRow> rows;

  /// Yang barisnya sudah tidak tampil tetapi partikelnya masih terbang.
  final List<DeletionRow> flights = [];
  late final StreamSubscription<DeleteProgress> _events;

  /// Tanpa animasi: baris langsung hilang.
  bool still = false;

  int doneCount = 0;
  int doneBytes = 0;
  int failedCount = 0;
  DeleteReport? report;
  bool broken = false;
  double clock = 0;
  double _rate = 1;
  double _lastStart = -1;

  int get total => plan.trashCount + plan.permanentCount;
  int get totalBytes => plan.trashBytes + plan.permanentBytes;
  int get waiting => math.max(0, total - doneCount - failedCount);

  /// Bagian yang benar-benar sudah terhapus, 0 sampai 1.
  double get fraction => totalBytes > 0
      ? (doneBytes / totalBytes).clamp(0, 1)
      : total == 0
      ? 0
      : (doneCount / total).clamp(0, 1);

  /// Selesai, dan tidak ada lagi yang masih terbang.
  bool get settled => report != null && flights.isEmpty;

  void _apply(DeleteProgress now) {
    if (now.planId != plan.id || report != null) return;
    doneCount = now.doneCount;
    doneBytes = now.doneBytes;
    failedCount = now.failedCount;
    for (final result in now.results) {
      _resolve(result.path, result.reason);
    }
    notifyListeners();
  }

  void _resolve(String path, String? reason) {
    for (final row in rows) {
      if (row.file.path != path || row.state != RowState.waiting) continue;
      if (reason != null) {
        row
          ..state = RowState.failed
          ..reason = reason;
      } else {
        _launch(row);
      }
      return;
    }
  }

  void _launch(DeletionRow row) {
    if (still) {
      rows.remove(row);
      return;
    }
    _lastStart = row.start = math.max(clock, _lastStart + _gap);
    row.state = RowState.flying;
    flights.add(row);
  }

  /// Hasil akhir dari Android menjadi patokan, juga bila ada kabar yang tertinggal.
  void finish(DeleteReport value) {
    doneCount = value.deletedCount + value.trashedCount;
    doneBytes = value.deletedBytes + value.trashedBytes;
    failedCount = value.failed.length;
    final reasons = {for (final item in value.failed) item.path: item.reason};
    for (final row in [...rows]) {
      final reason = reasons[row.file.path];
      // Bila dialog Android ditolak, yang belum dikabarkan memang tidak dihapus.
      if (reason == null && value.cancelled) continue;
      _resolve(row.file.path, reason);
    }
    report = value;
    if (flights.isNotEmpty) {
      final left = flights.map((r) => r.start).reduce(math.max) + flightTime;
      _rate = math.max(1, (left - clock) / _wrapUp);
    }
    notifyListeners();
  }

  /// Penghapusannya berhenti karena galat.
  void fail() {
    broken = true;
    notifyListeners();
  }

  void advance(double seconds) {
    clock += seconds * _rate;
    final before = rows.length + flights.length;
    rows.removeWhere(
      (row) => row.state == RowState.flying && clock - row.start >= fadeTime,
    );
    flights.removeWhere((row) => clock - row.start >= flightTime);
    if (rows.length + flights.length != before) notifyListeners();
  }

  /// Berhenti mendengarkan. Penghapusannya sendiri tidak terpengaruh.
  void close() => unawaited(_events.cancel());
}
