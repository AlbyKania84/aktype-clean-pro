import 'package:flutter/services.dart';

import 'cleaner_api.g.dart';

export 'cleaner_api.g.dart' hide CleanerHostApi;

/// Kegagalan dari sisi Android dengan pesan yang bisa ditampilkan.
class CleanerException implements Exception {
  const CleanerException(this.message, [this.detail]);
  final String message;

  /// Keterangan teknis untuk dilaporkan, tidak ditampilkan langsung.
  final String? detail;
}

abstract interface class CleanerRepository {
  Stream<WorkProgress> get progress;
  Future<PermissionStatus> permissions();
  Future<bool> isReviewApproved();
  Future<void> setReviewApproved();
  Future<Look> appearance();
  Future<void> saveAppearance(Look look);
  Future<bool> isWelcomeSeen();
  Future<void> setWelcomeSeen();
  Future<CleanMode> cleanMode();
  Future<String?> setCleanMode(CleanMode mode, {required bool understood});
  Future<HistoryList> history();
  Future<HistoryEntry?> historyEntry(int id);
  Future<String?> clearHistory();
  Future<ScanResult> scan({required bool startedByUser});
  Future<CleanResult> clean(CleanRequest request);
  Future<CleanResult?> lastResult();
  Future<String> appVersion();
  Stream<AnalyzeProgress> get analyzeProgress;

  /// Hasil per file selama [runDelete] berjalan.
  Stream<DeleteProgress> get deleteProgress;
  Stream<bool> get volumeChanges;
  Future<List<StorageVolumeInfo>> volumes();
  Future<StorageOverview?> analyzeStorage(String root);
  Future<void> cancelAnalysis();
  Future<List<AppUsage>> appUsage();
  Future<List<StorageItem>> listFolder(String path, StorageCategory? category);
  Future<List<StorageItem>> largestFiles(String root, int limit);
  Future<DeletePlan> planDelete(List<String> paths, StorageCategory? category);
  Future<DeleteReport> runDelete(int planId);
  Future<DuplicateResult?> findDuplicates({required bool fresh});
  Future<DuplicateResult> currentDuplicates();

  /// [emptied] satu lokasi dari tiap kelompok yang disetujui dihapus tanpa sisa.
  Future<DuplicatePlan> planDuplicates(
    List<String> paths, {
    List<String> emptied,
  });
  Future<DeleteReport> runDuplicates(int planId);
  Future<ManagedApps> managedApps();
  Future<Uint8List?> appIcon(String packageName);
  Future<AppActionReport> removeApps(
    List<String> packages,
    List<String> consented,
  );
  Future<AppActionReport> restoreApps(List<String> packages);
  Future<Uint8List?> preview(String path, int size);
  Future<String?> openFile(String path);
  Future<bool> openLink(String address);
  Future<void> setPathChoice(PathChoice choice);
  Future<ConnectionTest> testConnection();
  Future<bool> startPairing();
  Future<void> openWirelessDebugging();
  Future<String?> pairManually({
    required int port,
    required String code,
    required int connectPort,
  });
  Future<String?> setAutoConnect(bool enabled);
  Future<String?> setRootApproved(bool approved);
  Future<bool> requestShizuku();
  Future<void> openUsageAccess();
  Future<void> openAllFilesAccess();
  Future<void> openShizuku();
  Future<void> openAppInfo(String packageName);

  /// Perubahan izin mengembalikan null bila terbukti berlaku, selain itu alasannya.
  Future<AccessOverview> appAccess({bool startedByUser = false});
  Future<String?> setAppStart(String packageName, bool allowed);
  Future<String?> setAppNetwork(String packageName, NetworkMode mode);
  Future<String?> reapplyNetwork();
  Future<String?> setAppHidden(String packageName, bool hidden);
  Future<String?> showAllHidden();
  Future<String?> openHiddenApp(String packageName);
  Future<bool> openStartPage();
  Future<LoadOverview> appLoads({bool startedByUser = false});
  Future<StopReport> stopApp(String packageName);
  Future<StopReport> stopForGood(String packageName);
  Future<String?> allowRestart(String packageName);
  Future<LockOverview> lockOverview();
  Future<bool> lockAsk(LockAsk ask);
  Future<String?> setAppLocked(String packageName, bool locked);
  Future<String?> setLockEnabled(bool enabled);
  Future<String?> setLockOptions(bool useFingerprint, LockDelay delay);
  Future<String?> removeLockPattern();
  Future<void> openLockSetting(LockNeed need);
  Future<DeviceDetails> deviceDetails();
  Future<CpuLive> cpuLive();
  Future<MemoryLive> memoryLive();
  Future<BatteryLive> batteryLive();
  Future<BatteryHealth> batteryHealth();
  Future<BatteryHealth> setDesignCapacity(int? milliAmpHours);

  /// Null bila mulai, selain itu alasannya.
  Future<String?> startCharge();
  Future<void> stopCharge();
  Future<BatteryHealth> clearCharges();
  Future<LearnedBattery?> learnedCapacity({bool startedByUser = false});
  Future<DisplayLive> displayLive();
  Future<int> uptimeMs();

  /// Sensor menyala selama didengarkan.
  Stream<SensorLive> sensors();

  Future<GameOverview> gameOverview();
  Future<List<GameApp>> gameChoices();
  Future<void> setGame(String packageName, bool selected);

  /// Mengembalikan setelan yang berlaku setelah disimpan.
  Future<GameSettings> saveGameSettings(
    String packageName,
    GameSettings settings,
  );
  Future<List<GameApp>> keptApps();
  Future<void> setKept(String packageName, bool kept);
  Future<GameCheck> gameCheck(String packageName);

  /// Null bila mulai. [withMode] salah hanya mengukur, tanpa mengubah HP.
  /// [resume] melanjutkan game yang masih hidup tanpa menutupnya dulu.
  Future<String?> startGame(
    String packageName, {
    required bool withMode,
    bool resume,
  });

  /// Akhir sesi yang hasilnya belum ditampilkan, sekali saja.
  Future<GameStatus?> finishedGame();
  Future<bool> openGame();
  Future<void> endGame();
  Future<GameReports> gameReports(String packageName);
  Future<void> openOverlaySettings();
  Future<FpsLook> fpsLook();
  Future<FpsLook> saveFpsLook(FpsLook look);
  Future<FpsLook> resetFpsLook();

  /// Digambar oleh kode yang sama dengan tampilan di atas game.
  Future<Uint8List> fpsPreview(FpsLook look, double fps, int tenthsCelsius);
  Future<String?> retryGameRestore();

  /// Keadaan sekarang dikirim segera setelah didengarkan.
  Stream<GameStatus> gameStatus();
  Future<TerminalInfo> openTerminal();
  Future<void> closeTerminal();
  Future<TerminalCheck> checkTerminal(String text);
  Future<List<String>> terminalAnimation();
  Future<TerminalStart> runTerminal(
    int run,
    String text, {
    required bool confirmed,
  });
  Future<void> stopTerminal();
  Future<void> acceptTerminalNotice();
  Future<void> clearTerminalHistory();
  Future<void> setTerminalTextSize(int size);
  Future<String?> setTerminalProtected(bool protected);
  Future<void> shareText(String text);
  Stream<TerminalOutput> terminalOutput();
}

class AndroidCleanerRepository implements CleanerRepository {
  final _api = CleanerHostApi();

  @override
  Stream<WorkProgress> get progress => _api.progress();
  @override
  Future<PermissionStatus> permissions() => _guard(_api.permissions);
  @override
  Future<bool> isReviewApproved() => _guard(_api.isReviewApproved);
  @override
  Future<void> setReviewApproved() => _guard(_api.setReviewApproved);
  @override
  Future<Look> appearance() => _guard(_api.look);
  @override
  Future<void> saveAppearance(Look look) => _guard(() => _api.saveLook(look));
  @override
  Future<bool> isWelcomeSeen() => _guard(_api.isWelcomeSeen);
  @override
  Future<void> setWelcomeSeen() => _guard(_api.setWelcomeSeen);
  @override
  Future<CleanMode> cleanMode() => _guard(_api.cleanMode);
  @override
  Future<String?> setCleanMode(CleanMode mode, {required bool understood}) =>
      _guard(() => _api.setCleanMode(mode, understood));
  @override
  Future<HistoryList> history() => _guard(_api.history);
  @override
  Future<HistoryEntry?> historyEntry(int id) =>
      _guard(() => _api.historyEntry(id));
  @override
  Future<String?> clearHistory() => _guard(_api.clearHistory);
  @override
  Future<ScanResult> scan({required bool startedByUser}) =>
      _guard(() => _api.scan(startedByUser));
  @override
  Future<CleanResult> clean(CleanRequest request) =>
      _guard(() => _api.clean(request));
  @override
  Future<CleanResult?> lastResult() => _guard(_api.lastResult);
  @override
  Future<String> appVersion() => _guard(_api.appVersion);
  @override
  late final Stream<AnalyzeProgress> analyzeProgress = _api
      .analyzeProgress()
      .asBroadcastStream();
  @override
  late final Stream<DeleteProgress> deleteProgress = _api
      .deleteProgress()
      .asBroadcastStream();
  @override
  late final Stream<bool> volumeChanges = _api
      .volumeChanges()
      .asBroadcastStream();
  @override
  Future<List<StorageVolumeInfo>> volumes() => _guard(_api.volumes);
  @override
  Future<StorageOverview?> analyzeStorage(String root) =>
      _guard(() => _api.analyzeStorage(root));
  @override
  Future<void> cancelAnalysis() => _guard(_api.cancelAnalysis);
  @override
  Future<List<AppUsage>> appUsage() => _guard(_api.appUsage);
  @override
  Future<List<StorageItem>> listFolder(
    String path,
    StorageCategory? category,
  ) => _guard(() => _api.listFolder(path, category));
  @override
  Future<List<StorageItem>> largestFiles(String root, int limit) =>
      _guard(() => _api.largestFiles(root, limit));
  @override
  Future<DeletePlan> planDelete(
    List<String> paths,
    StorageCategory? category,
  ) => _guard(() => _api.planDelete(paths, category));
  @override
  Future<DeleteReport> runDelete(int planId) =>
      _guard(() => _api.runDelete(planId));
  @override
  Future<DuplicateResult?> findDuplicates({required bool fresh}) =>
      _guard(() => _api.findDuplicates(fresh));
  @override
  Future<DuplicateResult> currentDuplicates() => _guard(_api.currentDuplicates);
  @override
  Future<DuplicatePlan> planDuplicates(
    List<String> paths, {
    List<String> emptied = const [],
  }) => _guard(() => _api.planDuplicates(paths, emptied));
  @override
  Future<DeleteReport> runDuplicates(int planId) =>
      _guard(() => _api.runDuplicates(planId));
  @override
  Future<ManagedApps> managedApps() => _guard(_api.managedApps);
  @override
  Future<Uint8List?> appIcon(String packageName) =>
      _guard(() => _api.appIcon(packageName));
  @override
  Future<AppActionReport> removeApps(
    List<String> packages,
    List<String> consented,
  ) => _guard(() => _api.removeApps(packages, consented));
  @override
  Future<AppActionReport> restoreApps(List<String> packages) =>
      _guard(() => _api.restoreApps(packages));
  @override
  Future<Uint8List?> preview(String path, int size) =>
      _guard(() => _api.preview(path, size));
  @override
  Future<String?> openFile(String path) => _guard(() => _api.openFile(path));
  @override
  Future<bool> openLink(String address) => _guard(() => _api.openLink(address));
  @override
  Future<void> setPathChoice(PathChoice choice) =>
      _guard(() => _api.setPathChoice(choice));
  @override
  Future<ConnectionTest> testConnection() => _guard(_api.testConnection);
  @override
  Future<bool> startPairing() => _guard(_api.startPairing);
  @override
  Future<void> openWirelessDebugging() => _guard(_api.openWirelessDebugging);
  @override
  Future<String?> pairManually({
    required int port,
    required String code,
    required int connectPort,
  }) => _guard(() => _api.pairManually(port, code, connectPort));
  @override
  Future<String?> setAutoConnect(bool enabled) =>
      _guard(() => _api.setAutoConnect(enabled));
  @override
  Future<String?> setRootApproved(bool approved) =>
      _guard(() => _api.setRootApproved(approved));
  @override
  Future<bool> requestShizuku() => _guard(_api.requestShizuku);
  @override
  Future<void> openUsageAccess() => _guard(_api.openUsageAccess);
  @override
  Future<void> openAllFilesAccess() => _guard(_api.openAllFilesAccess);
  @override
  Future<void> openShizuku() => _guard(_api.openShizuku);
  @override
  Future<void> openAppInfo(String packageName) =>
      _guard(() => _api.openAppInfo(packageName));

  @override
  Future<AccessOverview> appAccess({bool startedByUser = false}) =>
      _guard(() => _api.appAccess(startedByUser));
  @override
  Future<String?> setAppStart(String packageName, bool allowed) =>
      _guard(() => _api.setAppStart(packageName, allowed));
  @override
  Future<String?> setAppNetwork(String packageName, NetworkMode mode) =>
      _guard(() => _api.setAppNetwork(packageName, mode));
  @override
  Future<String?> reapplyNetwork() => _guard(_api.reapplyNetwork);
  @override
  Future<String?> setAppHidden(String packageName, bool hidden) =>
      _guard(() => _api.setAppHidden(packageName, hidden));
  @override
  Future<String?> showAllHidden() => _guard(_api.showAllHidden);
  @override
  Future<String?> openHiddenApp(String packageName) =>
      _guard(() => _api.openHiddenApp(packageName));
  @override
  Future<bool> openStartPage() => _guard(_api.openStartPage);
  @override
  Future<LoadOverview> appLoads({bool startedByUser = false}) =>
      _guard(() => _api.appLoads(startedByUser));
  @override
  Future<StopReport> stopApp(String packageName) =>
      _guard(() => _api.stopApp(packageName));
  @override
  Future<StopReport> stopForGood(String packageName) =>
      _guard(() => _api.stopForGood(packageName));
  @override
  Future<String?> allowRestart(String packageName) =>
      _guard(() => _api.allowRestart(packageName));
  @override
  Future<LockOverview> lockOverview() => _guard(_api.lockOverview);
  @override
  Future<bool> lockAsk(LockAsk ask) => _guard(() => _api.lockAsk(ask));
  @override
  Future<String?> setAppLocked(String packageName, bool locked) =>
      _guard(() => _api.setAppLocked(packageName, locked));
  @override
  Future<String?> setLockEnabled(bool enabled) =>
      _guard(() => _api.setLockEnabled(enabled));
  @override
  Future<String?> setLockOptions(bool useFingerprint, LockDelay delay) =>
      _guard(() => _api.setLockOptions(useFingerprint, delay));
  @override
  Future<String?> removeLockPattern() => _guard(_api.removeLockPattern);
  @override
  Future<void> openLockSetting(LockNeed need) =>
      _guard(() => _api.openLockSetting(need));

  @override
  Future<DeviceDetails> deviceDetails() => _guard(_api.deviceDetails);
  @override
  Future<CpuLive> cpuLive() => _guard(_api.cpuLive);
  @override
  Future<MemoryLive> memoryLive() => _guard(_api.memoryLive);
  @override
  Future<BatteryLive> batteryLive() => _guard(_api.batteryLive);
  @override
  Future<BatteryHealth> batteryHealth() => _guard(_api.batteryHealth);
  @override
  Future<BatteryHealth> setDesignCapacity(int? milliAmpHours) =>
      _guard(() => _api.setDesignCapacity(milliAmpHours));
  @override
  Future<String?> startCharge() => _guard(_api.startCharge);
  @override
  Future<void> stopCharge() => _guard(_api.stopCharge);
  @override
  Future<BatteryHealth> clearCharges() => _guard(_api.clearCharges);
  @override
  Future<LearnedBattery?> learnedCapacity({bool startedByUser = false}) =>
      _guard(() => _api.learnedCapacity(startedByUser));
  @override
  Future<DisplayLive> displayLive() => _guard(_api.displayLive);
  @override
  Future<int> uptimeMs() => _guard(_api.uptimeMs);
  @override
  Stream<SensorLive> sensors() => _api.sensors();
  @override
  Future<TerminalInfo> openTerminal() => _guard(_api.openTerminal);
  @override
  Future<void> closeTerminal() => _guard(_api.closeTerminal);
  @override
  Future<List<String>> terminalAnimation() => _guard(_api.terminalAnimation);
  @override
  Future<TerminalCheck> checkTerminal(String text) =>
      _guard(() => _api.checkTerminal(text));
  @override
  Future<TerminalStart> runTerminal(
    int run,
    String text, {
    required bool confirmed,
  }) => _guard(() => _api.runTerminal(run, text, confirmed));
  @override
  Future<void> stopTerminal() => _guard(_api.stopTerminal);
  @override
  Future<void> acceptTerminalNotice() => _guard(_api.acceptTerminalNotice);
  @override
  Future<void> clearTerminalHistory() => _guard(_api.clearTerminalHistory);
  @override
  Future<void> setTerminalTextSize(int size) =>
      _guard(() => _api.setTerminalTextSize(size));
  @override
  Future<String?> setTerminalProtected(bool protected) =>
      _guard(() => _api.setTerminalProtected(protected));
  @override
  Future<void> shareText(String text) => _guard(() => _api.shareText(text));
  @override
  Stream<TerminalOutput> terminalOutput() => _api.terminalOutput();
  @override
  Future<GameOverview> gameOverview() => _guard(_api.gameOverview);
  @override
  Future<List<GameApp>> gameChoices() => _guard(_api.gameChoices);
  @override
  Future<void> setGame(String packageName, bool selected) =>
      _guard(() => _api.setGame(packageName, selected));
  @override
  Future<GameSettings> saveGameSettings(
    String packageName,
    GameSettings settings,
  ) => _guard(() => _api.saveGameSettings(packageName, settings));
  @override
  Future<List<GameApp>> keptApps() => _guard(_api.keptApps);
  @override
  Future<void> setKept(String packageName, bool kept) =>
      _guard(() => _api.setKept(packageName, kept));
  @override
  Future<GameCheck> gameCheck(String packageName) =>
      _guard(() => _api.gameCheck(packageName));
  @override
  Future<String?> startGame(
    String packageName, {
    required bool withMode,
    bool resume = false,
  }) => _guard(() => _api.startGame(packageName, withMode, resume));
  @override
  Future<GameStatus?> finishedGame() => _guard(_api.finishedGame);
  @override
  Future<bool> openGame() => _guard(_api.openGame);
  @override
  Future<void> endGame() => _guard(_api.endGame);
  @override
  Future<GameReports> gameReports(String packageName) =>
      _guard(() => _api.gameReports(packageName));
  @override
  Future<void> openOverlaySettings() => _guard(_api.openOverlaySettings);
  @override
  Future<FpsLook> fpsLook() => _guard(_api.fpsLook);
  @override
  Future<FpsLook> saveFpsLook(FpsLook look) =>
      _guard(() => _api.saveFpsLook(look));
  @override
  Future<FpsLook> resetFpsLook() => _guard(_api.resetFpsLook);
  @override
  Future<Uint8List> fpsPreview(FpsLook look, double fps, int tenthsCelsius) =>
      _guard(() => _api.fpsPreview(look, fps, tenthsCelsius));
  @override
  Future<String?> retryGameRestore() => _guard(_api.retryGameRestore);
  @override
  Stream<GameStatus> gameStatus() => _api.gameStatus();

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on PlatformException catch (e) {
      throw CleanerException(e.message ?? e.code, e.details?.toString());
    }
  }
}
