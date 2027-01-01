import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/cleaner_repository.dart';
import 'terminal_log.dart';

/// Keadaan satu layar Terminal. Semua perintah dimulai dari [run].
class TerminalController extends ChangeNotifier {
  TerminalController(this._repository) {
    _events = _repository.terminalOutput().listen(_receive);
  }

  final CleanerRepository _repository;
  final log = TerminalLog();
  late final StreamSubscription<TerminalOutput> _events;
  Timer? _clock;
  int _next = 0;
  bool _closed = false;

  TerminalInfo? info;
  String? problem;

  /// Terlama lebih dulu.
  List<String> history = const [];
  int? _place;
  String _draft = '';

  TerminalBlock? get running =>
      log.blocks.where((block) => block.running).firstOrNull;
  bool stopping = false;

  Future<void> load() async {
    try {
      final found = await _repository.openTerminal();
      if (_closed) return;
      info = found;
      history = found.history;
      problem = null;
    } on CleanerException catch (e) {
      problem = e.message;
    }
    if (!_closed) notifyListeners();
  }

  Future<TerminalCheck> check(String text) => _repository.checkTerminal(text);

  /// Menampilkan alasan tanpa menjalankan apa pun.
  void refuse(String command, String reason) {
    log.begin(_next++, command).refusal = reason;
    notifyListeners();
  }

  Future<void> run(String command, {required bool confirmed}) async {
    if (running != null) return;
    final block = log.begin(_next++, command);
    stopping = false;
    _place = null;
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      notifyListeners();
    });
    notifyListeners();
    TerminalStart start;
    try {
      start = await _repository.runTerminal(
        block.id,
        command,
        confirmed: confirmed,
      );
    } on CleanerException catch (e) {
      start = TerminalStart(problem: e.message, root: false, fresh: false);
    }
    if (_closed) return;
    if (start.problem case final reason?) {
      block
        ..refusal = reason
        ..routeProblem = !stopping;
      _stopClock();
      await load();
      return;
    }
    block
      ..connecting = false
      ..started ??= DateTime.now();
    if (start.fresh) {
      block.note = 'Sambungan baru: folder kerja dan variabel mulai dari awal.';
    }
    info
      ?..path = start.path
      ..root = start.root;
    history = [
      for (final old in history)
        if (old != command) old,
      command,
    ];
    if (history.length > 100) history = history.sublist(history.length - 100);
    notifyListeners();
  }

  void _receive(TerminalOutput output) {
    final block = log.blocks
        .where((block) => block.id == output.run)
        .firstOrNull;
    if (block == null) return;
    block
      ..connecting = false
      ..started ??= DateTime.now();
    for (final piece in output.pieces) {
      block.add(piece.text, error: piece.error);
    }
    log.trim();
    if (output.end case final end?) {
      block.end = end;
      stopping = false;
      _stopClock();
    }
    notifyListeners();
  }

  void _stopClock() {
    _clock?.cancel();
    _clock = null;
  }

  Future<void> stop() async {
    if (running == null || stopping) return;
    stopping = true;
    notifyListeners();
    await _repository.stopTerminal();
  }

  void clear() {
    log.clear();
    notifyListeners();
  }

  /// Menelusuri riwayat seperti di terminal. Null bila sudah di ujung.
  String? browse({required bool older, required String typed}) {
    if (history.isEmpty) return null;
    final place = _place;
    if (place == null) {
      if (!older) return null;
      _draft = typed;
      return history[_place = history.length - 1];
    }
    final next = place + (older ? -1 : 1);
    if (next < 0) return null;
    if (next >= history.length) {
      _place = null;
      return _draft;
    }
    return history[_place = next];
  }

  void edited() => _place = null;

  Future<void> clearHistory() async {
    await _repository.clearTerminalHistory();
    history = const [];
    _place = null;
    if (!_closed) notifyListeners();
  }

  Future<void> setTextSize(int size) async {
    info?.textSize = size;
    notifyListeners();
    await _repository.setTerminalTextSize(size);
  }

  Future<void> acceptNotice() async {
    info?.noticeSeen = true;
    await _repository.acceptTerminalNotice();
  }

  /// Null bila berhasil atau dibatalkan pengguna.
  Future<String?> protect(bool on) async {
    try {
      final lock = await _repository.lockOverview();
      if (!lock.hasPattern) {
        return 'Buat pola dulu di Izin aplikasi, tab Kunci';
      }
      if (!lock.mayChange && !await _repository.lockAsk(LockAsk.verify)) {
        return null;
      }
      final problem = await _repository.setTerminalProtected(on);
      await load();
      return problem;
    } on CleanerException catch (e) {
      return e.message;
    }
  }

  Future<void> unlock() async {
    await _repository.lockAsk(LockAsk.verify);
    await load();
  }

  @override
  void dispose() {
    _closed = true;
    _stopClock();
    unawaited(_events.cancel());
    unawaited(_repository.closeTerminal());
    super.dispose();
  }
}
