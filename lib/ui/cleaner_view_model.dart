import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/cleaner_repository.dart';
import '../util/format.dart';

enum Stage { home, scanning, working, result }

/// Langkah yang harus dilewati sebelum pembersihan boleh dimulai.
enum CleanGate { ready, needsReview, needsPath }

class CleanerViewModel extends ChangeNotifier {
  CleanerViewModel(this._repository);

  /// Di bawah angka ini HP dianggap sudah lega dan layar tampil tenang.
  static const calmThreshold = 150 * 1000 * 1000;

  final CleanerRepository _repository;
  StreamSubscription<WorkProgress>? _progressSubscription;
  bool _disposed = false;
  bool _reviewed = false;
  bool _filesReviewed = false;
  bool _loaded = false;

  /// Salinan untuk tampilan. Penentu sebenarnya ada di sisi Android.
  CleanMode mode = CleanMode.cacheOnly;
  bool welcomeSeen = false;
  HistoryList? history;

  Stage stage = Stage.home;
  bool scanning = false;
  bool includeCache = true;
  String? error;
  ScanResult? scan;
  CleanResult? result;
  CleanResult? lastResult;
  PermissionStatus? permissions;
  String? version;
  WorkProgress? progress;

  /// Kemajuan pengukuran aplikasi terakhir; tetap ada saat tahap berikutnya.
  WorkProgress? appProgress;
  final Set<String> selectedPaths = {};

  bool get reviewed => _reviewed;

  CleanerRepository get repository => _repository;

  int get cacheBytes =>
      scan?.apps.fold<int>(0, (sum, app) => sum + app.cacheBytes) ?? 0;
  int get filesBytes => _sum(scan?.files ?? const []);
  bool get cacheOnly => mode == CleanMode.cacheOnly;

  int get selectedFilesBytes => _sum(selectedFiles);

  /// Yang benar-benar dihapus bila Inti ditahan. Hanya ini yang boleh tampil di
  /// cincin; File sisa baru ikut setelah dipilih pengguna.
  int get selectedBytes => (includeCache ? cacheBytes : 0) + selectedFilesBytes;
  bool get hasSelection => includeCache || selectedPaths.isNotEmpty;

  /// File sisa yang bisa dihapus dalam mode ini, tetapi belum dipilih.
  int get waitingBytes => cacheOnly ? 0 : filesBytes - selectedFilesBytes;

  /// Cache yang belum terbaca mungkin masih ada isinya, jadi tetap boleh dicoba.
  bool get nothingToClean =>
      selectedPaths.isEmpty &&
      (!includeCache ||
          (scan != null &&
              scan!.cacheMeasured &&
              scan!.unreadApps == 0 &&
              cacheBytes == 0));

  /// Yang akan dihapus membutuhkan jalur pembersih yang belum siap.
  bool get needsPath =>
      permissions != null &&
      !permissions!.shellReady &&
      (includeCache ||
          selectedFiles.any(
            (f) => f.kind == JunkKind.orphan || f.kind == JunkKind.orphanMedia,
          ));

  Iterable<JunkFile> get selectedFiles => (scan?.files ?? const <JunkFile>[])
      .where((file) => selectedPaths.contains(file.path));

  /// Salah bila cache yang akan ikut dihapus belum diketahui ukurannya.
  bool get selectionMeasured =>
      scan != null && (scan!.cacheMeasured || !includeCache);
  bool get isCalm =>
      scan != null && scan!.cacheMeasured && selectedBytes < calmThreshold;

  bool get permissionsComplete {
    final p = permissions;
    return p != null && p.usageAccess && p.allFiles && p.shellReady;
  }

  /// Membaca yang tersimpan saja, supaya layar pembuka bisa segera muncul.
  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    _progressSubscription = _repository.progress.listen((event) {
      progress = event;
      if (event.phase == WorkPhase.scanApps) appProgress = event;
      _notify();
    }, onError: (Object _) {});
    await _attempt(() async {
      welcomeSeen = await _repository.isWelcomeSeen();
      mode = await _repository.cleanMode();
      _reviewed = await _repository.isReviewApproved();
      lastResult = await _repository.lastResult();
      version = await _repository.appVersion();
    });
    await loadHistory();
  }

  Future<void> start() async {
    await load();
    await refreshPermissions(rescanOnChange: false);
    await rescan();
  }

  /// Dipanggil saat kembali dari halaman pengaturan Android.
  Future<void> refreshPermissions({bool rescanOnChange = true}) async {
    final old = permissions;
    await _attempt(() async => permissions = await _repository.permissions());
    _notify();
    final now = permissions;
    final changed =
        old != null &&
        now != null &&
        (old.usageAccess != now.usageAccess ||
            old.allFiles != now.allFiles ||
            old.shellReady != now.shellReady);
    if (rescanOnChange && changed) await rescan();
  }

  /// Memindai dengan layar Pindai penuh. Tidak menghapus apa pun.
  /// Mengembalikan benar bila rinciannya siap dibuka.
  Future<bool> scanForReview() async {
    if (scanning || stage != Stage.home) return false;
    stage = Stage.scanning;
    await _scan(startedByUser: true);
    stage = Stage.home;
    _notify();
    return error == null;
  }

  /// Sisa aplikasi belum terbaca padahal jalurnya sudah disiapkan.
  bool get orphansWaiting =>
      !(scan?.orphansMeasured ?? true) && (permissions?.shellReady ?? false);

  Future<void> rescan() async {
    if (scanning || stage != Stage.home) return;
    await _scan();
  }

  /// Hanya pemindaian yang dimulai pengguna boleh menyalakan debugging nirkabel.
  Future<void> _scan({bool startedByUser = false}) async {
    scanning = true;
    error = null;
    progress = null;
    appProgress = null;
    _notify();
    await _attempt(() async {
      final fresh = await _repository.scan(startedByUser: startedByUser);
      scan = fresh;
      selectedPaths.retainAll(fresh.files.map((file) => file.path));
    });
    scanning = false;
    _notify();
  }

  Future<void> loadHistory() async {
    await _attempt(() async => history = await _repository.history());
    _notify();
  }

  Future<String?> clearHistory() async {
    String? problem;
    try {
      problem = await _repository.clearHistory();
    } on CleanerException catch (e) {
      problem = e.message;
    }
    await loadHistory();
    return problem;
  }

  Future<void> closeWelcome() async {
    welcomeSeen = true;
    await _attempt(_repository.setWelcomeSeen);
  }

  /// Null bila berhasil, selain itu alasannya.
  Future<String?> setMode(CleanMode value, {required bool understood}) async {
    String? problem;
    try {
      problem = await _repository.setCleanMode(value, understood: understood);
      mode = await _repository.cleanMode();
    } on CleanerException catch (e) {
      problem = e.message;
    }
    if (cacheOnly) selectedPaths.clear();
    _notify();
    return problem;
  }

  void setIncludeCache(bool value) {
    includeCache = value;
    _notify();
  }

  void toggleFiles(Iterable<JunkFile> files, bool selected) {
    if (cacheOnly) return;
    final paths = files.map((file) => file.path).toList();
    selected ? selectedPaths.addAll(paths) : selectedPaths.removeAll(paths);
    _notify();
  }

  /// Dipanggil hanya dari tombol persetujuan di layar Rincian.
  Future<void> approveReview() async {
    _reviewed = true;
    await _attempt(_repository.setReviewApproved);
  }

  /// Menghapus file sisa yang baru disetujui di layarnya, tanpa cache. Persetujuan
  /// itu tidak berlaku untuk cache, yang daftarnya belum dilihat.
  Future<void> filesOnly(Future<void> Function() action) async {
    final before = includeCache;
    includeCache = false;
    try {
      await action();
    } finally {
      includeCache = before;
      _filesReviewed = false;
      _notify();
    }
  }

  void approveFiles() => _filesReviewed = true;

  CleanGate get gate {
    final reviewed = _reviewed || (_filesReviewed && !includeCache);
    if (!reviewed || !hasSelection) return CleanGate.needsReview;
    final needsShell =
        includeCache ||
        selectedFiles.any(
          (f) => f.kind == JunkKind.orphan || f.kind == JunkKind.orphanMedia,
        );
    if (needsShell && !(permissions?.shellReady ?? false)) {
      return CleanGate.needsPath;
    }
    return CleanGate.ready;
  }

  /// Mengembalikan salah bila gagal total; layar tetap di Proses sampai
  /// [showResult] dipanggil agar animasi bisa selesai lebih dulu.
  Future<bool> clean() async {
    if (gate != CleanGate.ready || scanning || stage != Stage.home) {
      return false;
    }
    stage = Stage.working;
    error = null;
    progress = null;
    result = null;
    _notify();
    await _attempt(() async {
      result = await _repository.clean(
        CleanRequest(clearCache: includeCache, paths: selectedPaths.toList()),
      );
    });
    if (result == null) {
      stage = Stage.home;
      await loadHistory();
      _notify();
      return false;
    }
    lastResult = result;
    selectedPaths.clear();
    await loadHistory();
    return true;
  }

  int get freedBytes =>
      result == null ? 0 : result!.after.freeBytes - result!.before.freeBytes;

  /// Berhasil hanya bila ada yang benar-benar terhapus, ruang kosong naik, dan
  /// tidak ada bagian yang gagal. Hanya ini yang boleh memakai efek berhasil.
  bool get succeeded {
    final r = result;
    if (r == null || r.cacheError != null || r.failed.isNotEmpty) return false;
    final cacheShrank = (r.cacheBefore ?? 0) > (r.cacheAfter ?? 0);
    return freedBytes > 0 && (r.deletedCount > 0 || cacheShrank);
  }

  void showResult() {
    stage = Stage.result;
    _notify();
  }

  Future<void> finish() async {
    stage = Stage.home;
    _notify();
    await rescan();
  }

  Future<void> requestShizuku() async {
    await _attempt(_repository.requestShizuku);
    await refreshPermissions();
  }

  bool pathBusy = false;
  bool pathFailed = false;

  /// Hasil tindakan terakhir di Jalur pembersih.
  String? pathMessage;

  Future<void> setPathChoice(PathChoice choice) async {
    pathMessage = null;
    pathFailed = false;
    await _attempt(() => _repository.setPathChoice(choice));
    await refreshPermissions();
  }

  Future<void> testConnection() async {
    late ConnectionTest test;
    final done = await _onPath(() async {
      test = await _repository.testConnection();
      return test.problem;
    });
    if (!done) return;
    final name = switch (test.path) {
      ShellPath.shizuku => 'Shizuku',
      ShellPath.adb => 'ADB bawaan',
      ShellPath.root => 'root',
      null => 'jalur pembersih',
    };
    pathMessage =
        'Tersambung lewat $name sebagai ${test.isRoot ? 'root' : 'shell'} '
        'dalam ${formatSeconds(test.durationMs)}. Tidak ada yang dihapus.';
    _notify();
  }

  /// Salah bila notifikasi tidak diizinkan.
  Future<bool> startPairing() async {
    var started = false;
    await _attempt(() async => started = await _repository.startPairing());
    return started;
  }

  Future<bool> pairManually({
    required int port,
    required String code,
    required int connectPort,
  }) => _onPath(
    () => _repository.pairManually(
      port: port,
      code: code,
      connectPort: connectPort,
    ),
  );

  Future<bool> setAutoConnect(bool enabled) =>
      _onPath(() => _repository.setAutoConnect(enabled));

  Future<bool> setRootApproved(bool approved) =>
      _onPath(() => _repository.setRootApproved(approved));

  Future<void> openWirelessDebugging() =>
      _attempt(_repository.openWirelessDebugging);

  /// [action] mengembalikan alasan gagal, atau null bila berhasil.
  Future<bool> _onPath(Future<String?> Function() action) async {
    if (pathBusy) return false;
    pathBusy = true;
    pathFailed = false;
    pathMessage = null;
    _notify();
    try {
      pathMessage = await action();
    } on CleanerException catch (e) {
      pathMessage = e.message;
    }
    pathFailed = pathMessage != null;
    pathBusy = false;
    await refreshPermissions();
    return !pathFailed;
  }

  Future<void> openUsageAccess() => _attempt(_repository.openUsageAccess);
  Future<void> openAllFilesAccess() => _attempt(_repository.openAllFilesAccess);
  Future<void> openShizuku() => _attempt(_repository.openShizuku);
  Future<void> openAppInfo(String packageName) =>
      _attempt(() => _repository.openAppInfo(packageName));

  Future<void> _attempt(Future<void> Function() action) async {
    try {
      await action();
    } on CleanerException catch (e) {
      error = e.message;
      _notify();
    }
  }

  static int _sum(Iterable<JunkFile> files) =>
      files.fold(0, (sum, file) => sum + file.bytes);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _progressSubscription?.cancel();
    super.dispose();
  }
}
