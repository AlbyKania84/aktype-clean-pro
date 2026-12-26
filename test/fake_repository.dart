import 'dart:async';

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
      stuckCacheBytes: 0,
      cacheMeasured: true,
      foldersMeasured: true,
      filesMeasured: true,
      orphansMeasured: true,
    );

class FakeRepository implements CleanerRepository {
  FakeRepository({this.reviewed = false, this.shizuku = true, ScanResult? scan})
    : nextScan = scan ?? sampleScan();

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
  int freed = 5760000000;
  final events = StreamController<WorkProgress>.broadcast();

  @override
  Stream<WorkProgress> get progress => events.stream;
  @override
  Future<PermissionStatus> permissions() async => PermissionStatus(
    usageAccess: true,
    allFiles: true,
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
      deletedCount: request.paths.length,
      failed: [],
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
  );

  @override
  Stream<AnalyzeProgress> get analyzeProgress => analyzeEvents.stream;
  @override
  Future<StorageOverview?> analyzeStorage() async {
    analyses++;
    await holdAnalysis?.future;
    return analysisCancelled ? null : sampleOverview();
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
    ),
  ];
  @override
  Future<List<StorageItem>> listFolder(
    String path,
    StorageCategory? category,
  ) async =>
      folders[path] ?? (throw const CleanerException('Folder sudah tidak ada'));
  @override
  Future<List<StorageItem>> largestFiles(int limit) async => [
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
    return report;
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
}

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
  );
}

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
  freeBefore: 11200000000,
  freeAfter: 12200000000,
  cancelled: false,
);
