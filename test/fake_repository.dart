import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:aktype_clean_pro/data/cleaner_repository.dart';

const gb = 1000 * 1000 * 1000;
const root = '/storage/emulated/0';

ScanResult sampleScan({int cacheScale = 1, bool withFiles = true}) =>
    ScanResult(
      apps: [
        for (final (i, name) in const [
          'TikTok',
          'Instagram',
          'YouTube',
          'Chrome',
          'Shopee',
          'Spotify',
          'Telegram',
        ].indexed)
          AppCache(
            packageName: 'com.contoh.app$i',
            label: name,
            cacheBytes: (1400 - i * 190) * 1000 * 1000 ~/ cacheScale,
            stuckBytes: 0,
            internalBytes:
                (1000 - i * 190).clamp(0, 1000) * 1000 * 1000 ~/ cacheScale,
            folders: [
              FolderSize(
                path: '$root/Android/data/com.contoh.app$i/cache/video',
                bytes: 300000000 ~/ cacheScale,
                fileCount: 412,
              ),
              FolderSize(
                path: '$root/Android/data/com.contoh.app$i/cache/gambar',
                bytes: 100000000 ~/ cacheScale,
                fileCount: 96,
              ),
            ],
          ),
      ],
      files: [
        if (withFiles) ...[
          JunkFile(
            path: '$root/Download/game.apk',
            name: 'game.apk',
            bytes: 210000000,
            kind: JunkKind.apk,
            modifiedMs: 1,
          ),
          JunkFile(
            path: '$root/Download/Browser/editor.apk',
            name: 'editor.apk',
            bytes: 88000000,
            kind: JunkKind.apk,
            modifiedMs: 1,
          ),
          JunkFile(
            path: '$root/Game/debug.log',
            name: 'debug.log',
            bytes: 4200000,
            kind: JunkKind.logTemp,
            modifiedMs: 1,
          ),
          JunkFile(
            path: '$root/Android/data/com.game.lama',
            name: 'com.game.lama',
            bytes: 640000000,
            kind: JunkKind.orphan,
            modifiedMs: 1,
          ),
        ],
      ],
      storage: StorageInfo(totalBytes: 128 * gb, freeBytes: 11200000000),
      unreadApps: 0,
      stuckCacheBytes: 0,
      cacheMeasured: true,
      foldersMeasured: true,
      filesMeasured: true,
      orphansMeasured: true,
    );

DeviceDetails pocoM5s() => DeviceDetails(
  maker: 'Xiaomi',
  model: '2207117BPG',
  marketName: 'POCO M5s',
  chipCode: 'MT6785V/CD',
  chipMaker: 'Mediatek',
  chipName: 'Helio G95',
  chipNm: 12,
  abi: 'arm64-v8a',
  cores: [
    for (var i = 0; i < 6; i++)
      CpuCoreInfo(index: i, maxKhz: 2000000, type: 'Cortex-A55'),
    for (var i = 6; i < 8; i++)
      CpuCoreInfo(index: i, maxKhz: 2050000, type: 'Cortex-A76'),
  ],
  gpuName: 'Mali-G76 MC4',
  glVersion: '3.2',
  widthPx: 1080,
  heightPx: 2400,
  densityPpi: 409.4,
  inches: 6.43,
  refreshRates: [60],
  cameras: [
    CameraInfo(front: false, megapixels: 64.1),
    CameraInfo(front: false, megapixels: 8.0),
    CameraInfo(front: true, megapixels: 13.1),
  ],
  batteryCapacityMah: 5000,
  accelerometer: true,
  gyroscope: true,
  compass: true,
  light: true,
  androidVersion: '13',
  skin: 'MIUI 14',
  securityPatch: '2024-08-01',
  route: ShellPath.shizuku,
  rootDetected: false,
);

GameApp gameApp(
  String label,
  String packageName, {
  bool isGame = false,
  bool selected = false,
  bool fixed = false,
}) => GameApp(
  packageName: packageName,
  label: label,
  isGame: isGame,
  selected: selected || fixed,
  fixed: fixed,
);

GameReport gameReport({
  String packageName = 'g.Mobile Legends',
  bool withMode = true,
  double? average = 57,
  List<double?>? fps,
  bool interrupted = false,
  int? notifications = 6,
}) => GameReport(
  packageName: packageName,
  withMode: withMode,
  startedMs: DateTime.now().millisecondsSinceEpoch,
  playedMs: 42 * 60000,
  interrupted: interrupted,
  averageFps: average,
  lowestFps: average == null ? null : 46,
  fps:
      fps ??
      [for (var i = 0; i < 42; i++) i == 34 ? 46 : 55 + (i * 7 % 5).toDouble()],
  pointMs: 60000,
  startTenthsCelsius: 340,
  endTenthsCelsius: 412,
  batteryUsed: 11,
  notifications: notifications,
  closedApps: withMode ? 14 : null,
  mode: withMode ? GameModeResult.applied : null,
  scale: withMode ? 80 : null,
  ramBefore: withMode ? 1900000000 : null,
  ramAfter: withMode ? 2600000000 : null,
);

class FakeRepository implements CleanerRepository {
  FakeRepository({
    this.reviewed = false,
    this.shizuku = true,
    this.mode = CleanMode.full,
    this.welcomeSeen = true,
    ScanResult? scan,
  }) : nextScan = scan ?? sampleScan();

  CleanMode mode;
  bool welcomeSeen;
  String? modeProblem;
  List<HistoryEntry> entries = [];
  int unreadable = 0;

  bool reviewed;
  bool shizuku;
  PathChoice choice = PathChoice.auto;
  bool adbPaired = false;
  bool autoConnect = false;
  bool wifi = true;
  bool wireless = true;
  bool rootDetected = false;
  bool rootApproved = false;
  bool notifications = true;
  String? pathProblem;
  bool? lastScanByUser;
  ({int port, String code, int connectPort})? pairedWith;
  ScanResult nextScan;
  Object? cleanError;
  Completer<void>? holdClean;
  Completer<void>? holdScan;
  CleanResult? saved;
  CleanRequest? lastRequest;
  int scans = 0;
  String? cacheError;
  List<FailedItem> failed = [];
  int freed = 5760000000;
  final events = StreamController<WorkProgress>.broadcast();

  DeviceDetails device = pocoM5s();
  CpuLive cpu = CpuLive(
    khz: [800000, 1100000, null, 950000, 2000000, 1400000, 2050000, 1620000],
    thermalStatus: 0,
  );
  BatteryLive battery = BatteryLive(
    percent: 78,
    tenthsCelsius: 334,
    milliVolts: 4080,
    milliAmps: -412,
    charging: false,
    plugged: false,
    health: 2,
    technology: 'Li-poly',
  );
  int cpuReads = 0;
  int batteryReads = 0;
  int sensorListeners = 0;

  @override
  Future<DeviceDetails> deviceDetails() async => device;
  @override
  Future<CpuLive> cpuLive() async {
    cpuReads++;
    return cpu;
  }

  @override
  Future<MemoryLive> memoryLive() async => MemoryLive(
    total: 5700000000,
    available: 2100000000,
    threshold: 216000000,
    swapTotal: 3000000000,
    swapFree: 1800000000,
  );
  @override
  Future<BatteryLive> batteryLive() async {
    batteryReads++;
    return battery;
  }

  final health = BatteryHealth(
    designMah: 5000,
    designChosen: false,
    valid: 0,
    discarded: 0,
    runs: [],
  );
  LearnedBattery? learned;
  LearnedBattery? learnedAwake;
  String? learnedProblem;
  bool? learnedByUser;
  String? chargeProblem;

  @override
  Future<BatteryHealth> batteryHealth() async => health;

  @override
  Future<BatteryHealth> setDesignCapacity(int? milliAmpHours) async => health
    ..designMah = milliAmpHours
    ..designChosen = milliAmpHours != null;

  @override
  Future<String?> startCharge() async {
    if (chargeProblem == null) {
      health.running = ChargeRunning(fromPercent: 21, percent: 34);
    }
    return chargeProblem;
  }

  @override
  Future<void> stopCharge() async => health
    ..running = null
    ..problem =
        'Baterai baru naik 13%, butuh paling sedikit 40% tanpa dicabut.';

  @override
  Future<BatteryHealth> clearCharges() async => health
    ..runs = []
    ..valid = 0
    ..discarded = 0
    ..capacityMah = null;

  @override
  Future<LearnedBattery?> learnedCapacity({bool startedByUser = false}) async {
    learnedByUser = startedByUser;
    if (startedByUser && learnedProblem != null) {
      throw CleanerException(learnedProblem!);
    }
    if (startedByUser && learned?.asleep == true) return learnedAwake;
    return learned;
  }

  @override
  Future<DisplayLive> displayLive() async =>
      DisplayLive(refreshRate: 60.0001, brightness: 118, brightnessMax: 255);
  // Mode Gaming. Kategori awal ditentukan di sisi Android, jadi di sini apa adanya.
  final gameSettings = <String, GameSettings>{};
  final gameApps = <GameApp>[];
  final kept = <GameApp>[
    gameApp('Telepon', 'a.telepon', fixed: true),
    gameApp('WhatsApp', 'com.whatsapp', selected: true),
  ];
  final reports = <String, GameReports>{};
  final gameCalls = <String>[];
  final gameEvents = StreamController<GameStatus>.broadcast(sync: true);
  GameStatus gameNow = GameStatus(phase: GamePhase.idle, withMode: true);
  GameCheck check = GameCheck(
    backgroundApps: 14,
    performance: false,
    freeRam: 1900000000,
  );
  bool usageForGames = true;
  bool overlayAllowed = false;
  String? restoreProblem;
  String? startProblem;

  void addGame(String label, GameCategory category, {int scale = 100}) {
    gameApps.add(gameApp(label, 'g.$label', isGame: true, selected: true));
    gameSettings['g.$label'] = GameSettings(
      category: category,
      categoryChosen: false,
      scale: scale,
      scaleChosen: false,
      closeApps: true,
      performance: true,
      saverOff: true,
      overlay: false,
    );
  }

  void emitGame(GameStatus status) {
    gameNow = status;
    gameEvents.add(status);
  }

  @override
  Future<GameOverview> gameOverview() async => GameOverview(
    games: [
      for (final app in gameApps.where((a) => a.selected))
        GameEntry(
          packageName: app.packageName,
          label: app.label,
          settings: gameSettings[app.packageName]!,
          lastPlayedMs:
              (reports[app.packageName]?.withMode ??
                      reports[app.packageName]?.withoutMode)
                  ?.startedMs,
        ),
    ],
    usageAccess: usageForGames,
    shellReady: shizuku,
    overlayAllowed: overlayAllowed,
    restoreProblem: restoreProblem,
  );
  @override
  Future<List<GameApp>> gameChoices() async => gameApps;
  @override
  Future<void> setGame(String packageName, bool selected) async {
    gameApps.firstWhere((a) => a.packageName == packageName).selected =
        selected;
    gameSettings[packageName] ??= GameSettings(
      category: GameCategory.none,
      categoryChosen: false,
      scale: 100,
      scaleChosen: false,
      closeApps: true,
      performance: true,
      saverOff: true,
      overlay: false,
    );
  }

  @override
  Future<GameSettings> saveGameSettings(
    String packageName,
    GameSettings settings,
  ) async => gameSettings[packageName] = settings;
  @override
  Future<List<GameApp>> keptApps() async => kept;
  @override
  Future<void> setKept(String packageName, bool selected) async =>
      kept.firstWhere((a) => a.packageName == packageName).selected = selected;
  @override
  Future<GameCheck> gameCheck(String packageName) async => check;
  @override
  Future<String?> startGame(
    String packageName, {
    required bool withMode,
    bool resume = false,
  }) async {
    gameCalls.add('mulai $packageName $withMode${resume ? ' lanjut' : ''}');
    return startProblem;
  }

  GameStatus? unseen;
  @override
  Future<GameStatus?> finishedGame() async {
    final found = unseen;
    unseen = null;
    return found;
  }

  @override
  Future<bool> openGame() async {
    gameCalls.add('buka');
    return true;
  }

  @override
  Future<void> endGame() async => gameCalls.add('selesai');
  @override
  Future<GameReports> gameReports(String packageName) async =>
      reports[packageName] ?? GameReports();
  @override
  Future<void> openOverlaySettings() async => gameCalls.add('izin tampil');

  FpsLook look = firstLook();
  FpsLook? previewed;
  static FpsLook firstLook() => FpsLook(
    size: 0,
    opacity: 60,
    temperature: false,
    locked: false,
    portrait: FpsSpot.topLeft,
    landscape: FpsSpot.topLeft,
  );
  @override
  Future<FpsLook> fpsLook() async => look;
  @override
  Future<FpsLook> saveFpsLook(FpsLook next) async => look = next;
  @override
  Future<FpsLook> resetFpsLook() async => look = firstLook();
  @override
  Future<Uint8List> fpsPreview(
    FpsLook next,
    double fps,
    int tenthsCelsius,
  ) async {
    previewed = next;
    return base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
    );
  }

  @override
  Future<String?> retryGameRestore() async {
    gameCalls.add('kembalikan');
    return restoreProblem = null;
  }

  @override
  Stream<GameStatus> gameStatus() async* {
    yield gameNow;
    yield* gameEvents.stream;
  }

  @override
  Future<int> uptimeMs() async => (2 * 24 + 4) * 3600 * 1000 + 59000;
  @override
  Stream<SensorLive> sensors() {
    late final StreamController<SensorLive> events;
    events = StreamController(
      onListen: () {
        sensorListeners++;
        events.add(SensorLive(x: 0.1, y: 9.74, z: -0.02, lux: 118));
      },
      onCancel: () => sensorListeners--,
    );
    return events.stream;
  }

  @override
  Stream<WorkProgress> get progress => events.stream;
  @override
  Future<PermissionStatus> permissions() async => PermissionStatus(
    usageAccess: true,
    allFiles: allFiles,
    shizukuInstalled: true,
    shizukuRunning: shizuku,
    shizukuGranted: shizuku,
    choice: choice,
    shellReady: switch (choice) {
      PathChoice.auto => shizuku || adbPaired || rootApproved,
      PathChoice.shizuku => shizuku,
      PathChoice.adb => adbPaired,
      PathChoice.root => rootApproved,
    },
    adbPaired: adbPaired,
    autoConnect: autoConnect,
    wifiConnected: wifi,
    wirelessDebugging: wireless,
    rootDetected: rootDetected,
    rootApproved: rootApproved,
    isXiaomi: true,
  );
  @override
  Future<bool> isReviewApproved() async => reviewed;
  @override
  Future<void> setReviewApproved() async => reviewed = true;
  Look savedLook = Look(
    theme: AppTheme.dark,
    amoledAtNight: false,
    effect: HoldEffect.collapse,
  );

  @override
  Future<Look> appearance() async => savedLook;
  @override
  Future<void> saveAppearance(Look look) async => savedLook = look;
  @override
  Future<bool> isWelcomeSeen() async => welcomeSeen;
  @override
  Future<void> setWelcomeSeen() async => welcomeSeen = true;
  @override
  Future<CleanMode> cleanMode() async => mode;
  @override
  Future<String?> setCleanMode(
    CleanMode value, {
    required bool understood,
  }) async {
    if (value == CleanMode.full && !understood) return 'Perlu persetujuan';
    if (modeProblem == null) mode = value;
    return modeProblem;
  }

  @override
  Future<HistoryList> history() async => HistoryList(
    entries: [for (final entry in entries) entry.summary],
    unreadable: unreadable,
    maxEntries: 100,
    maxFiles: 5000,
  );
  @override
  Future<HistoryEntry?> historyEntry(int id) async =>
      entries.where((entry) => entry.summary.id == id).firstOrNull;
  @override
  Future<String?> clearHistory() async {
    entries = [];
    unreadable = 0;
    return null;
  }

  @override
  Future<ScanResult> scan({required bool startedByUser}) async {
    scans++;
    lastScanByUser = startedByUser;
    await holdScan?.future;
    return nextScan;
  }

  @override
  Future<CleanResult> clean(CleanRequest request) async {
    lastRequest = request;
    await holdClean?.future;
    if (cleanError case final error?) throw error;
    return saved = CleanResult(
      before: StorageInfo(totalBytes: 128 * gb, freeBytes: 11200000000),
      after: StorageInfo(totalBytes: 128 * gb, freeBytes: 11200000000 + freed),
      cacheBefore: 5810000000,
      cacheAfter: 92000000,
      deletedCount: request.paths.length - failed.length,
      failed: failed,
      cacheError: cacheError,
      commandOutput: cacheError == null ? 'Kode keluar 1\nFailure' : null,
      path: shizuku ? ShellPath.shizuku : ShellPath.adb,
      commandMs: request.clearCache ? 2140 : null,
      finishedAtMs: DateTime(2026, 7, 5, 9, 4).millisecondsSinceEpoch,
      apps: [
        if (cacheError == null)
          for (final app in nextScan.apps)
            AppChange(
              packageName: app.packageName,
              label: app.label,
              beforeBytes: app.cacheBytes,
              afterBytes: 13000000,
              internalBefore: app.internalBytes,
              internalAfter: 3000000,
              folders: [
                for (final folder in app.folders)
                  FolderChange(
                    path: folder.path,
                    beforeBytes: folder.bytes,
                    afterBytes: 5000000,
                    beforeFiles: folder.fileCount,
                    afterFiles: 2,
                  ),
              ],
            ),
      ],
      kinds: [],
    );
  }

  @override
  Future<CleanResult?> lastResult() async => saved;
  @override
  Future<String> appVersion() async => '1.2.0 (4)';

  final analyzeEvents = StreamController<AnalyzeProgress>.broadcast();
  Completer<void>? holdAnalysis;
  int analyses = 0;
  int cancels = 0;
  bool analysisCancelled = false;
  final Map<String, List<StorageItem>> folders = sampleFolders();
  ({List<String> paths, StorageCategory? category})? planned;
  int? ran;
  DeleteReport report = sampleReport();
  DeletePlan nextPlan = DeletePlan(
    id: 7,
    trashCount: 2,
    trashBytes: 3 * gb,
    permanentCount: 1,
    permanentBytes: gb,
    locations: ['DCIM/Camera', 'Proyek'],
    largest: [
      PlannedFile(
        path: '$root/DCIM/Camera/liburan.mp4',
        bytes: 2 * gb,
        kind: StorageCategory.videos,
      ),
      PlannedFile(
        path: '$root/Proyek/rekaman.mp4',
        bytes: gb,
        kind: StorageCategory.videos,
      ),
      PlannedFile(
        path: '$root/Proyek/arsip.zip',
        bytes: gb,
        kind: StorageCategory.other,
      ),
    ],
  );
  final deleteEvents = StreamController<DeleteProgress>.broadcast();
  Completer<void>? holdDelete;
  @override
  Stream<DeleteProgress> get deleteProgress => deleteEvents.stream;

  @override
  Stream<AnalyzeProgress> get analyzeProgress => analyzeEvents.stream;
  final volumeEvents = StreamController<bool>.broadcast();
  List<StorageVolumeInfo> mounted = [internalVolume()];
  final List<String> analyzedRoots = [];

  @override
  Stream<bool> get volumeChanges => volumeEvents.stream;
  @override
  Future<List<StorageVolumeInfo>> volumes() async => mounted;
  @override
  Future<StorageOverview?> analyzeStorage(String root) async {
    analyzedRoots.add(root);
    analyses++;
    await holdAnalysis?.future;
    if (!mounted.any((volume) => volume.root == root)) {
      throw const CleanerException('Kartu SD dilepas saat dipindai');
    }
    if (analysisCancelled) return null;
    return root == cardRoot ? cardOverview() : sampleOverview();
  }

  @override
  Future<void> cancelAnalysis() async {
    cancels++;
    analysisCancelled = true;
    if (holdAnalysis case final hold? when !hold.isCompleted) hold.complete();
  }

  @override
  Future<List<AppUsage>> appUsage() async => [
    AppUsage(
      packageName: 'com.contoh.app0',
      label: 'TikTok',
      appBytes: 400000000,
      dataBytes: 900000000,
      cacheBytes: 1400000000,
      unread: false,
    ),
    AppUsage(
      packageName: 'com.contoh.gagal',
      label: 'Gagal Baca',
      appBytes: 0,
      dataBytes: 0,
      cacheBytes: 0,
      unread: true,
    ),
  ];
  @override
  Future<List<StorageItem>> listFolder(
    String path,
    StorageCategory? category,
  ) async =>
      folders[path] ?? (throw const CleanerException('Folder sudah tidak ada'));
  @override
  Future<List<StorageItem>> largestFiles(String root, int limit) async => [
    for (final items in folders.values)
      for (final item in items)
        if (!item.isFolder) item,
  ];
  @override
  Future<DeletePlan> planDelete(
    List<String> paths,
    StorageCategory? category,
  ) async {
    planned = (paths: paths, category: category);
    return nextPlan;
  }

  @override
  Future<DeleteReport> runDelete(int planId) async {
    ran = planId;
    await holdDelete?.future;
    return report;
  }

  Completer<void>? holdDuplicates;
  bool allFiles = true;
  bool? searchedFresh;
  DuplicateResult duplicates = sampleDuplicates();
  List<String>? plannedCopies;
  List<String>? plannedEmpty;
  bool browser = true;
  final List<String> opened = [];

  @override
  Future<DuplicateResult?> findDuplicates({required bool fresh}) async {
    searchedFresh = fresh;
    await holdDuplicates?.future;
    return analysisCancelled ? null : duplicates;
  }

  @override
  Future<DuplicateResult> currentDuplicates() async => duplicates;
  @override
  Future<DuplicatePlan> planDuplicates(
    List<String> paths, {
    List<String> emptied = const [],
  }) async {
    plannedCopies = paths;
    plannedEmpty = emptied;
    return DuplicatePlan(
      id: 9,
      items: [
        for (final group in duplicates.groups)
          for (final copy in group.copies)
            if (paths.contains(copy.path))
              DuplicatePlanItem(
                path: copy.path,
                keptPath: group.copies
                    .where((other) => !paths.contains(other.path))
                    .firstOrNull
                    ?.path,
                bytes: group.bytes,
                goesToTrash: copy.goesToTrash,
                place: copy.place,
              ),
      ],
    );
  }

  @override
  Future<DeleteReport> runDuplicates(int planId) async {
    ran = planId;
    duplicates = DuplicateResult(
      groups: duplicates.groups.skip(1).toList(),
      totalGroups: duplicates.totalGroups - 1,
      savableBytes: 9000000,
      filesRead: 0,
      unreadable: 0,
      durationMs: 0,
      volumes: duplicates.volumes,
    );
    return report;
  }

  @override
  Future<Uint8List?> preview(String path, int size) async => null;
  @override
  Future<String?> openFile(String path) async {
    opened.add(path);
    return 'Tidak ada aplikasi untuk membuka file ini';
  }

  @override
  Future<bool> openLink(String address) async {
    opened.add(address);
    return browser;
  }

  @override
  Future<void> setPathChoice(PathChoice value) async => choice = value;
  @override
  Future<ConnectionTest> testConnection() async => ConnectionTest(
    problem: pathProblem,
    path: pathProblem == null ? ShellPath.adb : null,
    isRoot: false,
    durationMs: 840,
  );
  @override
  Future<bool> startPairing() async => notifications;
  @override
  Future<void> openWirelessDebugging() async {}
  @override
  Future<String?> pairManually({
    required int port,
    required String code,
    required int connectPort,
  }) async {
    pairedWith = (port: port, code: code, connectPort: connectPort);
    adbPaired = pathProblem == null;
    return pathProblem;
  }

  @override
  Future<String?> setAutoConnect(bool enabled) async {
    if (pathProblem == null) autoConnect = enabled;
    return pathProblem;
  }

  @override
  Future<String?> setRootApproved(bool approved) async {
    if (pathProblem == null) rootApproved = approved;
    return pathProblem;
  }

  @override
  Future<bool> requestShizuku() async => shizuku = true;
  @override
  Future<void> openUsageAccess() async {}
  @override
  Future<void> openAllFilesAccess() async {}
  @override
  Future<void> openShizuku() async {}
  @override
  Future<void> openAppInfo(String packageName) async {}

  AccessOverview access = sampleAccess();
  final accessAsks = <bool>[];
  final accessChanges = <String>[];
  String? accessProblem;

  AppAccess _app(String name) =>
      access.apps.firstWhere((app) => app.packageName == name);

  String? _change(String what, void Function() apply) {
    accessChanges.add(what);
    if (accessProblem == null) apply();
    return accessProblem;
  }

  @override
  Future<AccessOverview> appAccess({bool startedByUser = false}) async {
    accessAsks.add(startedByUser);
    if (startedByUser) access.asleep = false;
    return access;
  }

  @override
  Future<String?> setAppStart(String packageName, bool allowed) async =>
      _change(
        'start $packageName $allowed',
        () => _app(packageName).startAllowed = allowed,
      );

  @override
  Future<String?> setAppNetwork(String packageName, NetworkMode mode) async =>
      _change('network $packageName ${mode.name}', () {
        _app(packageName)
          ..network = mode
          ..wantedNetwork = mode;
      });

  @override
  Future<String?> reapplyNetwork() async =>
      _change('reapply', () => access.lostNetwork = 0);

  void _hide(String packageName, bool hidden) => _app(packageName)
    ..enabled = !hidden
    ..hiddenHere = hidden;

  @override
  Future<String?> setAppHidden(String packageName, bool hidden) async =>
      _change('hidden $packageName $hidden', () => _hide(packageName, hidden));

  @override
  Future<String?> showAllHidden() async => _change('show all', () {
    for (final app in access.apps) {
      if (app.hiddenHere) _hide(app.packageName, false);
    }
  });

  @override
  Future<String?> openHiddenApp(String packageName) async =>
      _change('open $packageName', () => _hide(packageName, false));

  @override
  Future<bool> openStartPage() async => false;

  LoadOverview load = sampleLoads();
  final loadAsks = <bool>[];
  final stopped = <String>[];
  StopReport stopReport = StopReport(
    outcome: StopOutcome.stopped,
    unapplied: [],
  );

  @override
  Future<LoadOverview> appLoads({bool startedByUser = false}) async {
    loadAsks.add(startedByUser);
    return load;
  }

  @override
  Future<StopReport> stopApp(String packageName) async {
    stopped.add(packageName);
    return stopReport;
  }

  @override
  Future<StopReport> stopForGood(String packageName) async {
    stopped.add('selamanya $packageName');
    load.prevented = [PreventedApp(packageName: packageName, label: 'Musik')];
    return stopReport;
  }

  @override
  Future<String?> allowRestart(String packageName) async =>
      _change('allow $packageName', () => load.prevented = []);

  // Terminal ADB
  TerminalInfo terminal = TerminalInfo(
    path: ShellPath.adb,
    root: false,
    locked: false,
    hasPattern: false,
    protected: false,
    noticeSeen: true,
    textSize: 13,
    xiaomi: true,
    history: ['id', 'df -h'],
  );
  TerminalCheck Function(String text) terminalCheck = (text) =>
      TerminalCheck(command: text, risks: []);
  TerminalStart terminalStart = TerminalStart(
    path: ShellPath.adb,
    root: false,
    fresh: false,
  );
  final terminalCalls = <String>[];
  final terminalEvents = StreamController<TerminalOutput>.broadcast();

  void terminalSays(
    int run,
    String text, {
    String errors = '',
    TerminalEnd? end,
  }) => terminalEvents.add(
    TerminalOutput(
      run: run,
      pieces: [
        if (text.isNotEmpty) TerminalPiece(text: text, error: false),
        if (errors.isNotEmpty) TerminalPiece(text: errors, error: true),
      ],
      end: end,
    ),
  );

  @override
  Future<TerminalInfo> openTerminal() async {
    terminalCalls.add('buka');
    return terminal;
  }

  List<String> animation = ['1', '1', '1'];
  @override
  Future<List<String>> terminalAnimation() async => animation;
  @override
  Future<void> closeTerminal() async => terminalCalls.add('tutup');
  @override
  Future<TerminalCheck> checkTerminal(String text) async => terminalCheck(text);
  @override
  Future<TerminalStart> runTerminal(
    int run,
    String text, {
    required bool confirmed,
  }) async {
    terminalCalls.add('jalan $run ${confirmed ? 'disetujui ' : ''}$text');
    return terminalStart;
  }

  @override
  Future<void> stopTerminal() async => terminalCalls.add('henti');
  @override
  Future<void> acceptTerminalNotice() async => terminalCalls.add('mengerti');
  @override
  Future<void> clearTerminalHistory() async =>
      terminalCalls.add('hapus riwayat');
  @override
  Future<void> setTerminalTextSize(int size) async =>
      terminalCalls.add('huruf $size');
  @override
  Future<String?> setTerminalProtected(bool protected) async {
    terminalCalls.add('lindungi $protected');
    terminal.protected = protected;
    return null;
  }

  @override
  Future<void> shareText(String text) async =>
      terminalCalls.add('bagikan $text');
  @override
  Stream<TerminalOutput> terminalOutput() => terminalEvents.stream;

  LockOverview lock = sampleLock();
  final lockChanges = <String>[];
  String? lockProblem;

  String? _lock(String what, void Function() apply) {
    lockChanges.add(what);
    if (lockProblem == null) apply();
    return lockProblem;
  }

  @override
  Future<LockOverview> lockOverview() async => lock;

  @override
  Future<bool> lockAsk(LockAsk ask) async {
    lockChanges.add('ask ${ask.name}');
    lock
      ..mayChange = true
      ..hasPattern = true;
    return true;
  }

  @override
  Future<String?> setAppLocked(String packageName, bool locked) async => _lock(
    'lock $packageName $locked',
    () => lock.apps.firstWhere((app) => app.packageName == packageName).locked =
        locked,
  );

  @override
  Future<String?> setLockEnabled(bool enabled) async => _lock(
    'enabled $enabled',
    () => lock
      ..enabled = enabled
      ..running = enabled,
  );

  @override
  Future<String?> setLockOptions(bool useFingerprint, LockDelay delay) async =>
      _lock(
        'options $useFingerprint ${delay.name}',
        () => lock
          ..useFingerprint = useFingerprint
          ..delay = delay,
      );

  @override
  Future<String?> removeLockPattern() async => _lock(
    'remove',
    () => lock
      ..enabled = false
      ..hasPattern = false,
  );

  @override
  Future<void> openLockSetting(LockNeed need) async =>
      lockChanges.add('open ${need.name}');

  List<ManagedApp> managed = sampleManaged();
  int listSize = 5417;
  CleanerException? managedError;
  ({List<String> packages, List<String> consented})? removedWith;
  List<String>? restoredWith;
  String? stopAfterFirst;

  @override
  Future<ManagedApps> managedApps() async {
    if (managedError case final error?) throw error;
    return ManagedApps(
      apps: managed,
      listDate: '2026-12-23',
      listSize: listSize,
    );
  }

  @override
  Future<Uint8List?> appIcon(String packageName) async => null;
  @override
  Future<AppActionReport> removeApps(
    List<String> packages,
    List<String> consented,
  ) async {
    removedWith = (packages: packages, consented: consented);
    return _switch(packages, installed: false);
  }

  @override
  Future<AppActionReport> restoreApps(List<String> packages) async {
    restoredWith = packages;
    return _switch(packages, installed: true);
  }

  AppActionReport _switch(List<String> packages, {required bool installed}) {
    final done = stopAfterFirst == null ? packages : packages.take(1).toList();
    final labels = {for (final app in managed) app.packageName: app.label};
    managed = [
      for (final app in managed)
        if (!done.contains(app.packageName))
          app
        else if (app.system)
          managedApp(
            app.label,
            app.packageName,
            app.risk,
            installed: installed,
            description: app.description,
          ),
    ];
    return AppActionReport(
      items: [
        for (final name in done)
          AppActionItem(packageName: name, label: labels[name]!, done: true),
      ],
      stopped: stopAfterFirst,
    );
  }
}

const cardRoot = '/storage/1234-ABCD';

StorageVolumeInfo internalVolume() => StorageVolumeInfo(
  root: root,
  label: 'Memori internal',
  kind: VolumeKind.internal,
  readOnly: false,
  totalBytes: 128 * gb,
  freeBytes: 11200000000,
);

StorageVolumeInfo cardVolume({bool readOnly = false}) => StorageVolumeInfo(
  root: cardRoot,
  label: 'Kartu SD',
  kind: VolumeKind.sdCard,
  readOnly: readOnly,
  totalBytes: 64 * gb,
  freeBytes: 40 * gb,
);

StorageOverview cardOverview() => StorageOverview(
  totalBytes: 64 * gb,
  freeBytes: 40 * gb,
  systemBytes: gb,
  categories: [
    for (final (key, size) in [
      (StorageCategory.photos, 8),
      (StorageCategory.videos, 12),
      (StorageCategory.audio, 3),
      (StorageCategory.documents, 0),
      (StorageCategory.downloads, 0),
      (StorageCategory.other, 0),
    ])
      CategoryTotal(category: key, bytes: size * gb, count: size * 10),
  ],
  appsMeasured: true,
  filesMeasured: true,
  unreadableFolders: 0,
  durationMs: 900,
);

StorageOverview sampleOverview() {
  const sizes = {
    StorageCategory.apps: (31 * gb, 214),
    StorageCategory.photos: (9 * gb, 4210),
    StorageCategory.videos: (22 * gb, 318),
    StorageCategory.audio: (2 * gb, 640),
    StorageCategory.documents: (gb, 512),
    StorageCategory.downloads: (6 * gb, 87),
    StorageCategory.other: (3 * gb, 9120),
  };
  final counted = sizes.values.fold(0, (sum, size) => sum + size.$1);
  return StorageOverview(
    totalBytes: 128 * gb,
    freeBytes: 11200000000,
    systemBytes: 128 * gb - 11200000000 - counted,
    categories: [
      for (final MapEntry(:key, value: (bytes, count)) in sizes.entries)
        CategoryTotal(category: key, bytes: bytes, count: count),
    ],
    appsMeasured: true,
    filesMeasured: true,
    unreadableFolders: 0,
    durationMs: 3200,
    downloadsPath: '$root/Download',
  );
}

DuplicateCopy copyOf(
  String path, {
  int day = 1,
  StorageCategory kind = StorageCategory.photos,
  CopyPlace place = CopyPlace.normal,
  bool trash = true,
}) => DuplicateCopy(
  path: '$root/$path',
  modifiedMs: DateTime(2026, 3, day, 8, 30).millisecondsSinceEpoch,
  kind: kind,
  place: place,
  goesToTrash: trash,
);

DuplicateResult sampleDuplicates() => DuplicateResult(
  groups: [
    DuplicateGroup(
      bytes: 84000000,
      copies: [
        copyOf(
          'DCIM/Camera/VID_20260301_083000.mp4',
          kind: StorageCategory.videos,
        ),
        copyOf(
          'Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Video/VID-20260302-WA0004.mp4',
          day: 2,
          kind: StorageCategory.videos,
          place: CopyPlace.whatsapp,
        ),
      ],
    ),
    DuplicateGroup(
      bytes: 3000000,
      copies: [
        copyOf(
          'Download/laporan.pdf',
          kind: StorageCategory.documents,
          trash: false,
        ),
        copyOf(
          'Download/laporan (1).pdf',
          day: 3,
          kind: StorageCategory.documents,
          trash: false,
        ),
        copyOf(
          'Documents/Kerja/laporan.pdf',
          day: 5,
          kind: StorageCategory.documents,
          trash: false,
        ),
        copyOf(
          'Android/media/org.lain/laporan.pdf',
          day: 6,
          kind: StorageCategory.documents,
          place: CopyPlace.appFolder,
          trash: false,
        ),
      ],
    ),
  ],
  totalGroups: 2,
  savableBytes: 93000000,
  filesRead: 12250,
  unreadable: 3,
  durationMs: 8400,
  volumes: [internalVolume()],
);

StorageItem item(
  String path,
  int bytes, {
  int files = 0,
  bool selectable = true,
  int day = 1,
}) => StorageItem(
  path: '$root/$path',
  name: path.split('/').last,
  isFolder: files > 0,
  bytes: bytes,
  fileCount: files > 0 ? files : 1,
  modifiedMs: DateTime(2026, 3, day, 8, 30).millisecondsSinceEpoch,
  selectable: selectable,
  readable: true,
);

Map<String, List<StorageItem>> sampleFolders() => {
  root: [
    item('DCIM', 18 * gb, files: 3100, selectable: false),
    item('Proyek', 5 * gb, files: 3),
    item('catatan.zip', 200000000),
  ],
  '$root/DCIM': [item('DCIM/Camera', 18 * gb, files: 3100)],
  '$root/Proyek': [
    item('Proyek/Lama', 3 * gb, files: 1, day: 2),
    item('Proyek/rekaman.mp4', gb, day: 3),
    item('Proyek/arsip.zip', gb, day: 9),
  ],
  '$root/Proyek/Lama': [item('Proyek/Lama/besar.mkv', 3 * gb)],
};

DeleteReport sampleReport() => DeleteReport(
  deletedCount: 1,
  deletedBytes: gb,
  trashedCount: 1,
  trashedBytes: 2 * gb,
  failed: [
    FailedItem(
      path: '$root/Proyek/rekaman.mp4',
      reason: 'File berubah sejak dianalisis',
    ),
  ],
  spaces: [SpaceChange(before: 11200000000, after: 12200000000)],
  cancelled: false,
  warnings: [],
);

HistorySummary sampleSummary({
  int id = 1,
  HistorySource source = HistorySource.clean,
  bool interrupted = false,
  bool cache = true,
  int freed = 5720000000,
  int deleted = 0,
  int trashed = 0,
  int failed = 0,
  int pending = 0,
}) => HistorySummary(
  id: id,
  source: source,
  mode: cache ? CleanMode.cacheOnly : CleanMode.full,
  startedMs: DateTime(2026, 7, id, 9, 4).millisecondsSinceEpoch,
  finishedMs: interrupted ? null : 1,
  interrupted: interrupted,
  cacheIncluded: cache,
  cacheMeasured: cache && !interrupted,
  cacheFreedBytes: cache && !interrupted ? freed : 0,
  cacheApps: cache && !interrupted && freed > 0 ? 2 : 0,
  deletedCount: deleted,
  deletedBytes: deleted * 1000000,
  trashedCount: trashed,
  trashedBytes: trashed * 2000000,
  failedCount: failed,
  pendingCount: pending,
  path: cache ? ShellPath.adb : null,
  spaces: [
    if (!interrupted) SpaceChange(before: 11200000000, after: 16960000000),
  ],
);

List<HistoryEntry> sampleHistory() => [
  HistoryEntry(
    summary: sampleSummary(id: 3),
    apps: [
      HistoryApp(
        packageName: 'a',
        label: 'Instagram',
        beforeBytes: 900000000,
        afterBytes: 880000000,
      ),
      HistoryApp(
        packageName: 'b',
        label: 'TikTok',
        beforeBytes: 5800000000,
        afterBytes: 100000000,
      ),
      HistoryApp(
        packageName: 'c',
        label: 'Peta',
        beforeBytes: 50000000,
        afterBytes: 50000000,
      ),
    ],
    files: [],
    omittedFiles: 0,
  ),
  HistoryEntry(
    summary: sampleSummary(
      id: 2,
      source: HistorySource.analyzer,
      cache: false,
      deleted: 1,
      trashed: 2,
      failed: 1,
    ),
    apps: [],
    files: [
      HistoryFile(
        path: '$root/Uji/arsip.zip',
        bytes: 1000000,
        outcome: FileOutcome.deleted,
      ),
      HistoryFile(
        path: '$root/DCIM/uji.jpg',
        bytes: 2000000,
        outcome: FileOutcome.trashed,
        expiresMs: DateTime(2026, 8, 1).millisecondsSinceEpoch,
      ),
      HistoryFile(
        path: '$root/DCIM/uji2.jpg',
        bytes: 2000000,
        outcome: FileOutcome.trashed,
      ),
      HistoryFile(
        path: '$root/Uji/b.bin',
        bytes: 1000,
        outcome: FileOutcome.failed,
        reason: 'Ditolak oleh sistem',
      ),
    ],
    omittedFiles: 12000,
  ),
  HistoryEntry(
    summary: sampleSummary(id: 1, interrupted: true, pending: 1),
    apps: [
      HistoryApp(packageName: 'b', label: 'TikTok', beforeBytes: 5800000000),
    ],
    files: [
      HistoryFile(
        path: '$root/Download/x.apk',
        bytes: 5,
        outcome: FileOutcome.pending,
      ),
    ],
    omittedFiles: 0,
  ),
];

ManagedApp managedApp(
  String label,
  String packageName,
  AppRisk risk, {
  bool installed = true,
  bool system = true,
  String? locked,
  String description = '',
  List<String> neededBy = const [],
  bool sizeUnread = false,
}) => ManagedApp(
  packageName: packageName,
  label: label,
  installed: installed,
  system: system,
  updated: false,
  enabled: true,
  risk: risk,
  description: description,
  neededBy: neededBy,
  needsOwnConsent:
      risk == AppRisk.risky ||
      risk == AppRisk.danger ||
      (risk == AppRisk.unknown && system),
  locked: locked,
  sizeUnread: sizeUnread,
  sizeBytes: installed && !sizeUnread ? 48000000 : null,
  dataBytes: installed && !sizeUnread ? 12000000 : null,
);

AccessOverview sampleAccess() {
  AppAccess app(
    String label,
    String name, {
    bool enabled = true,
    bool allowed = false,
    String? warning,
    String? locked,
  }) => AppAccess(
    packageName: name,
    label: label,
    system: false,
    launchable: true,
    enabled: enabled,
    hiddenHere: false,
    startAllowed: allowed,
    startLocked: locked,
    warning: warning,
    network: NetworkMode.free,
    networkLocked: locked,
    hideLocked: locked,
  );
  return AccessOverview(
    apps: [
      app(
        'Aktype Clean Pro',
        'id.abukania.aktype_clean_pro',
        locked: 'Aplikasi ini sendiri',
      ),
      app('Game', 'com.contoh.game', allowed: true),
      app('Lama', 'com.contoh.lama', enabled: false),
      app('Musik', 'com.contoh.musik'),
      app(
        'Pesan',
        'com.contoh.pesan',
        allowed: true,
        warning: 'Pesan bisa terlambat masuk',
      ),
    ],
    startKind: StartKind.maker,
    asleep: false,
    lostNetwork: 0,
    reapplied: 0,
  );
}

LockOverview sampleLock() => LockOverview(
  enabled: false,
  running: false,
  hasPattern: false,
  mayChange: true,
  phoneSecure: true,
  fingerprintReady: true,
  useFingerprint: true,
  delay: LockDelay.atOnce,
  steps: [
    LockStep(need: LockNeed.usage, required: true, done: true),
    LockStep(need: LockNeed.overlay, required: true, done: false),
    LockStep(need: LockNeed.notifications, required: false, done: true),
    LockStep(need: LockNeed.battery, required: false, done: false),
    LockStep(need: LockNeed.popup, required: false),
    LockStep(need: LockNeed.autostart, required: false, done: true),
  ],
  apps: [
    LockApp(packageName: 'com.contoh.galeri', label: 'Galeri', locked: false),
    LockApp(
      packageName: 'com.contoh.telepon',
      label: 'Telepon',
      locked: false,
      exempt: 'Aplikasi telepon',
    ),
  ],
);

LoadOverview sampleLoads() {
  AppLoad app(
    String label,
    String name,
    int megabytes,
    double cpu, {
    List<ServiceLoad>? services = const [],
    String? locked,
  }) => AppLoad(
    packageName: name,
    label: label,
    system: locked != null,
    ownBytes: megabytes * 1000000,
    processes: 2,
    services: services,
    cpuPercent: cpu,
    stopLocked: locked,
  );
  return LoadOverview(
    totalBytes: 6000000000,
    freeBytes: 2400000000,
    asleep: false,
    prevented: [],
    apps: [
      app('Game', 'com.contoh.game', 700, 12.5),
      app(
        'Musik',
        'com.contoh.musik',
        200,
        1.2,
        services: [
          ServiceLoad(
            name: 'com.contoh.musik.Pemutar',
            foreground: true,
            runningMs: 7260000,
          ),
        ],
      ),
      app(
        'Sistem Android',
        'android',
        1100,
        3.4,
        services: null,
        locked: 'Bagian inti Android',
      ),
    ],
  );
}

List<ManagedApp> sampleManaged() => [
  managedApp(
    'Analytics',
    'com.miui.analytics',
    AppRisk.safe,
    description: 'Contoh penjelasan. Safe to remove.',
  ),
  managedApp('Browser', 'com.contoh.browser', AppRisk.safe),
  managedApp('Galeri', 'com.contoh.galeri', AppRisk.careful),
  managedApp('Peluncur', 'com.contoh.peluncur', AppRisk.risky),
  managedApp(
    'UI Sistem',
    'com.android.systemui',
    AppRisk.danger,
    locked: 'Bagian inti Android',
  ),
  managedApp('Layanan pabrik', 'com.contoh.pabrik', AppRisk.unknown),
  managedApp('Game', 'com.game.uji', AppRisk.unknown, system: false),
  managedApp('Musik', 'com.contoh.musik', AppRisk.safe, installed: false),
];
