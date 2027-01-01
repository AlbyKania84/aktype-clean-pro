import 'package:pigeon/pigeon.dart';

// Jalankan ulang setelah mengubah berkas ini:
//   dart run pigeon --input pigeons/cleaner_api.dart
@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/data/cleaner_api.g.dart',
    kotlinOut: 'android/app/src/main/kotlin/id/abukania/aktype_clean_pro/CleanerApi.g.kt',
    kotlinOptions: KotlinOptions(package: 'id.abukania.aktype_clean_pro'),
    dartPackageName: 'aktype_clean_pro',
  ),
)
/// Urutannya tersimpan di hasil terakhir, jadi yang baru ditambahkan di belakang.
enum JunkKind { apk, logTemp, orphan, orphanMedia, emptyFolder }

enum ShellPath { shizuku, adb, root }

enum PathChoice { auto, shizuku, adb, root }

/// Disimpan dan ditegakkan di sisi Android, bukan hanya di layar.
enum CleanMode { cacheOnly, full }

/// Urutannya disimpan lewat nama, jadi boleh ditambah.
enum AppTheme { dark, amoled, light, phone }

/// Efek saat Inti ditahan.
enum HoldEffect { collapse, ring, waves, warp }

class Look {
  Look({
    required this.theme,
    required this.amoledAtNight,
    required this.effect,
  });
  final AppTheme theme;

  /// Hanya dipakai bila temanya mengikuti HP.
  final bool amoledAtNight;
  final HoldEffect effect;
}

enum HistorySource { clean, analyzer, duplicates, appsRemoved, appsRestored }

enum FileOutcome { pending, deleted, trashed, failed, skipped, restored }

/// Tingkat risiko menghapus aplikasi. Urutannya dari yang paling ringan;
/// [unknown] berarti tidak ada di daftar dan tidak pernah disebut aman.
enum AppRisk { safe, careful, risky, danger, unknown }

enum WorkPhase {
  scanApps,
  scanFiles,
  readFolders,
  trimCache,
  deleteFiles,
  measure,
}

class StorageInfo {
  StorageInfo({required this.totalBytes, required this.freeBytes});
  int totalBytes;
  int freeBytes;
}

/// Satu folder di dalam cache eksternal aplikasi. File yang langsung berada di
/// folder cache dicatat dengan path folder cache itu sendiri.
class FolderSize {
  FolderSize({
    required this.path,
    required this.bytes,
    required this.fileCount,
  });
  String path;
  int bytes;
  int fileCount;
}

class AppCache {
  AppCache({
    required this.packageName,
    required this.label,
    required this.cacheBytes,
    required this.stuckBytes,
    required this.internalBytes,
    required this.folders,
  });
  String packageName;
  String label;

  /// Yang masih bisa dihapus; [stuckBytes] sudah dikurangkan.
  int cacheBytes;
  int stuckBytes;

  /// Bagian yang isinya tidak bisa dibaca tanpa root.
  int internalBytes;
  List<FolderSize> folders;
}

class JunkFile {
  JunkFile({
    required this.path,
    required this.name,
    required this.bytes,
    required this.kind,
    required this.modifiedMs,
    this.title,
    this.note,
    this.innerCount,
  });
  String path;
  String name;
  int bytes;
  JunkKind kind;
  int modifiedMs;

  /// Nama dan versi aplikasi dari isi file APK.
  String? title;

  /// Status pemasangan file APK.
  String? note;

  /// Jumlah foto, video, dan audio di folder sisa, atau jumlah folder kosong di dalamnya
  /// termasuk dirinya sendiri.
  int? innerCount;
}

class PermissionStatus {
  PermissionStatus({
    required this.usageAccess,
    required this.allFiles,
    required this.shizukuInstalled,
    required this.shizukuRunning,
    required this.shizukuGranted,
    required this.choice,
    required this.shellReady,
    required this.adbPaired,
    required this.autoConnect,
    required this.wifiConnected,
    required this.wirelessDebugging,
    required this.rootDetected,
    required this.rootApproved,
    required this.isXiaomi,
    this.activePath,
  });
  bool usageAccess;
  bool allFiles;
  bool shizukuInstalled;
  bool shizukuRunning;
  bool shizukuGranted;
  PathChoice choice;

  /// Ada jalur yang sudah disetujui untuk [choice].
  bool shellReady;
  bool adbPaired;
  bool autoConnect;
  bool wifiConnected;
  bool wirelessDebugging;
  bool rootDetected;
  bool rootApproved;
  bool isXiaomi;

  /// Jalur terakhir yang benar-benar tersambung.
  ShellPath? activePath;
}

class ScanResult {
  ScanResult({
    required this.apps,
    required this.files,
    required this.storage,
    required this.stuckCacheBytes,
    required this.unreadApps,
    required this.cacheMeasured,
    required this.filesMeasured,
    required this.orphansMeasured,
    required this.foldersMeasured,
  });
  List<AppCache> apps;
  List<JunkFile> files;
  StorageInfo storage;

  /// Cache yang tersisa setelah pembersihan terakhir, tidak ikut dihitung di [apps].
  int stuckCacheBytes;

  /// Jumlah aplikasi yang ukuran cachenya tidak terbaca.
  int unreadApps;

  /// Salah bila izin terkait belum ada, sehingga nilainya bukan nol sungguhan.
  bool cacheMeasured;
  bool filesMeasured;
  bool orphansMeasured;
  bool foldersMeasured;
}

class CleanRequest {
  CleanRequest({required this.clearCache, required this.paths});
  bool clearCache;
  List<String> paths;
}

class FailedItem {
  FailedItem({required this.path, required this.reason});
  String path;
  String reason;
}

/// Ukuran satu folder sebelum dan sesudah, keduanya dari pengukuran nyata.
class FolderChange {
  FolderChange({
    required this.path,
    required this.beforeBytes,
    required this.afterBytes,
    required this.beforeFiles,
    required this.afterFiles,
  });
  String path;
  int beforeBytes;
  int afterBytes;
  int beforeFiles;
  int afterFiles;
}

class AppChange {
  AppChange({
    required this.packageName,
    required this.label,
    required this.beforeBytes,
    required this.afterBytes,
    required this.internalBefore,
    required this.internalAfter,
    required this.folders,
  });
  String packageName;
  String label;
  int beforeBytes;
  int afterBytes;
  int internalBefore;
  int internalAfter;
  List<FolderChange> folders;
}

class KindChange {
  KindChange({
    required this.kind,
    required this.beforeBytes,
    required this.afterBytes,
    required this.folders,
  });
  JunkKind kind;
  int beforeBytes;
  int afterBytes;
  List<FolderChange> folders;
}

class CleanResult {
  CleanResult({
    required this.finishedAtMs,
    required this.before,
    required this.after,
    required this.cacheBefore,
    required this.cacheAfter,
    required this.deletedCount,
    required this.failed,
    required this.apps,
    required this.kinds,
    this.cacheError,
    this.commandOutput,
    this.path,
    this.commandMs,
  });
  int finishedAtMs;
  StorageInfo before;
  StorageInfo after;

  /// Null bila izin akses penggunaan belum ada.
  int? cacheBefore;
  int? cacheAfter;
  int deletedCount;
  List<FailedItem> failed;
  List<AppChange> apps;
  List<KindChange> kinds;
  String? cacheError;

  /// Kode keluar dan keluaran asli `pm trim-caches`, tanpa diubah.
  String? commandOutput;

  /// Jalur yang dipakai, null bila tidak ada yang tersambung.
  ShellPath? path;

  /// Lama perintah hapus cache berjalan.
  int? commandMs;
}

class ConnectionTest {
  ConnectionTest({
    required this.problem,
    required this.path,
    required this.isRoot,
    required this.durationMs,
  });

  /// Null bila tersambung.
  String? problem;
  ShellPath? path;
  bool isRoot;
  int durationMs;
}

class WorkProgress {
  WorkProgress({
    required this.phase,
    required this.done,
    required this.total,
    this.freedBytes,
  });
  WorkPhase phase;
  int done;
  int total;

  /// Ruang kosong terukur saat ini dikurangi saat penghapusan dimulai.
  /// Null bila penghapusan belum mulai.
  int? freedBytes;
}

enum StorageCategory {
  apps,
  photos,
  videos,
  audio,
  documents,
  downloads,
  other,
}

/// [sample] dihitung per file; [compare] dan [verify] per byte yang dibaca.
enum AnalyzePhase { apps, files, delete, sample, compare, verify, manage }

class AnalyzeProgress {
  AnalyzeProgress({
    required this.phase,
    required this.done,
    required this.total,
  });
  AnalyzePhase phase;
  int done;

  /// Nol bila jumlahnya memang belum diketahui.
  int total;
}

class CategoryTotal {
  CategoryTotal({
    required this.category,
    required this.bytes,
    required this.count,
  });
  StorageCategory category;
  int bytes;
  int count;
}

enum VolumeKind { internal, sdCard, usb, other }

/// Satu penyimpanan yang terpasang, dengan kapasitasnya sendiri.
class StorageVolumeInfo {
  StorageVolumeInfo({
    required this.root,
    required this.label,
    required this.kind,
    required this.readOnly,
    required this.totalBytes,
    required this.freeBytes,
  });
  String root;
  String label;
  VolumeKind kind;
  bool readOnly;
  int totalBytes;
  int freeBytes;
}

/// Ruang kosong satu volume sebelum dan sesudah. [volume] null berarti memori
/// internal.
class SpaceChange {
  SpaceChange({this.volume, required this.before, required this.after});
  String? volume;
  int before;
  int after;
}

class StorageOverview {
  StorageOverview({
    required this.totalBytes,
    required this.freeBytes,
    required this.systemBytes,
    required this.categories,
    required this.appsMeasured,
    required this.filesMeasured,
    required this.unreadableFolders,
    required this.durationMs,
    this.downloadsPath,
  });
  int totalBytes;
  int freeBytes;

  /// Sisa kapasitas yang tidak bisa dirinci: sistem Android dan lainnya.
  int systemBytes;

  /// Aplikasi hanya ada di memori internal.
  List<CategoryTotal> categories;
  bool appsMeasured;
  bool filesMeasured;
  int unreadableFolders;
  int durationMs;

  /// Lokasi folder Download di volume ini, bila ada.
  String? downloadsPath;
}

class AppUsage {
  AppUsage({
    required this.packageName,
    required this.label,
    required this.appBytes,
    required this.dataBytes,
    required this.cacheBytes,
    required this.unread,
  });
  String packageName;
  String label;

  /// Ukurannya tidak terbaca, jadi angkanya nol tanpa arti.
  bool unread;
  int appBytes;

  /// Tanpa cache.
  int dataBytes;
  int cacheBytes;
}

class StorageItem {
  StorageItem({
    required this.path,
    required this.name,
    required this.isFolder,
    required this.bytes,
    required this.fileCount,
    required this.modifiedMs,
    required this.selectable,
    required this.readable,
  });
  String path;
  String name;
  bool isFolder;
  int bytes;
  int fileCount;
  int modifiedMs;

  /// Salah untuk folder inti yang tidak boleh dihapus sekaligus.
  bool selectable;
  bool readable;
}

enum NetworkMode { free, wifiOnly, blocked }

/// Sakelar yang tersedia di HP ini.
enum StartKind {
  /// Autostart buatan pembuat HP.
  maker,

  /// Pembatasan latar belakang milik Android.
  background,
}

class AppAccess {
  AppAccess({
    required this.packageName,
    required this.label,
    required this.system,
    required this.launchable,
    required this.enabled,
    required this.hiddenHere,
    this.startAllowed,
    this.startLocked,
    this.warning,
    this.network,
    this.wantedNetwork,
    this.networkLocked,
    this.hideLocked,
  });
  String packageName;
  String label;
  bool system;
  bool launchable;
  bool enabled;

  /// Disembunyikan dari aplikasi ini, bukan dinonaktifkan di tempat lain.
  bool hiddenHere;

  /// Null bila tidak terbaca.
  bool? startAllowed;
  String? startLocked;

  /// Akibat membatasi aplikasi ini, misalnya pesan terlambat.
  String? warning;

  /// Yang berlaku menurut Android, atau null bila tidak terbaca.
  NetworkMode? network;

  /// Pilihan pengguna yang tersimpan.
  NetworkMode? wantedNetwork;
  String? networkLocked;
  String? hideLocked;
}

class AccessOverview {
  AccessOverview({
    required this.apps,
    required this.startKind,
    required this.asleep,
    required this.lostNetwork,
    required this.reapplied,
    this.networkProblem,
    this.problem,
  });
  List<AppAccess> apps;
  StartKind startKind;

  /// Jalurnya belum tersambung, jadi keadaannya belum dibaca.
  bool asleep;

  /// Jumlah pilihan jaringan yang tersimpan tetapi tidak berlaku lagi.
  int lostNetwork;

  /// Jumlah yang baru saja dipasang lagi karena jalurnya sudah tersambung.
  int reapplied;

  /// Alasan pembatasan jaringan tidak tersedia di HP ini.
  String? networkProblem;
  String? problem;
}

class ServiceLoad {
  ServiceLoad({
    required this.name,
    required this.foreground,
    required this.runningMs,
  });
  String name;
  bool foreground;
  int runningMs;
}

class AppLoad {
  AppLoad({
    required this.packageName,
    required this.label,
    required this.system,
    required this.ownBytes,
    required this.processes,
    this.services,
    this.cpuPercent,
    this.stopLocked,
  });
  String packageName;
  String label;
  bool system;

  /// Memori milik aplikasi sendiri, tanpa bagian yang dipakai bersama.
  int ownBytes;
  int processes;

  /// Null bila tidak terbaca, dan untuk bagian inti Android.
  List<ServiceLoad>? services;

  /// Bagian dari seluruh CPU, atau null pada pembacaan pertama.
  double? cpuPercent;
  String? stopLocked;
}

class LoadOverview {
  LoadOverview({
    required this.totalBytes,
    required this.freeBytes,
    required this.apps,
    required this.asleep,
    required this.prevented,
    this.problem,
  });
  int totalBytes;
  int freeBytes;
  List<AppLoad> apps;
  bool asleep;

  /// Aplikasi yang dicegah menyala lagi dari sini.
  List<PreventedApp> prevented;
  String? problem;
}

enum StopOutcome { stopped, restarted, failed }

class StopReport {
  StopReport({required this.outcome, required this.unapplied, this.reason});
  StopOutcome outcome;

  /// Pencegah yang ditolak HP. Teks teknis dipisah dengan tab.
  List<String> unapplied;
  String? reason;
}

enum LockAsk { verify, create, reset }

enum LockDelay { atOnce, oneMinute, fiveMinutes }

enum LockNeed { usage, overlay, notifications, battery, popup, autostart }

class LockStep {
  LockStep({required this.need, required this.required, this.done});
  LockNeed need;

  /// Tanpa ini kuncinya tidak bisa menyala.
  bool required;

  /// Null bila HP tidak membuka keadaannya.
  bool? done;
}

class LockApp {
  LockApp({
    required this.packageName,
    required this.label,
    required this.locked,
    this.exempt,
  });
  String packageName;
  String label;
  bool locked;

  /// Alasan tidak boleh dikunci.
  String? exempt;
}

class LockOverview {
  LockOverview({
    required this.enabled,
    required this.running,
    required this.hasPattern,
    required this.mayChange,
    required this.phoneSecure,
    required this.fingerprintReady,
    required this.useFingerprint,
    required this.delay,
    required this.steps,
    required this.apps,
  });
  bool enabled;
  bool running;
  bool hasPattern;

  /// Salah bila kuncinya harus dibuka dulu. Daftar aplikasinya saat itu kosong.
  bool mayChange;
  bool phoneSecure;
  bool fingerprintReady;
  bool useFingerprint;
  LockDelay delay;
  List<LockStep> steps;
  List<LockApp> apps;
}

class PreventedApp {
  PreventedApp({required this.packageName, required this.label});
  String packageName;
  String label;
}

/// Isi persis yang akan dihapus, dihitung sebelum pengguna menyetujui.
class DeletePlan {
  DeletePlan({
    required this.id,
    required this.trashCount,
    required this.trashBytes,
    required this.permanentCount,
    required this.permanentBytes,
    required this.locations,
    required this.largest,
    this.volume,
  });
  int id;

  /// Foto, video, dan audio yang masuk sampah Android dan bisa dipulihkan.
  int trashCount;
  int trashBytes;
  int permanentCount;
  int permanentBytes;
  List<String> locations;

  /// Beberapa file terbesar menurut urutan penghapusannya.
  List<PlannedFile> largest;

  /// Null berarti memori internal.
  String? volume;
}

class PlannedFile {
  PlannedFile({required this.path, required this.bytes, required this.kind});
  String path;
  int bytes;
  StorageCategory kind;
}

/// Hasil satu file yang sudah dicoba.
class FileResult {
  FileResult({required this.path, this.reason});
  String path;

  /// Null bila file itu benar-benar hilang dari tempatnya.
  String? reason;
}

/// Kemajuan nyata satu penghapusan sejak awal.
class DeleteProgress {
  DeleteProgress({
    required this.planId,
    required this.doneCount,
    required this.doneBytes,
    required this.failedCount,
    required this.results,
  });
  int planId;

  /// Yang gagal tidak ikut dihitung.
  int doneCount;
  int doneBytes;
  int failedCount;

  /// Hanya untuk file di [DeletePlan.largest].
  List<FileResult> results;
}

class DeleteReport {
  DeleteReport({
    required this.deletedCount,
    required this.deletedBytes,
    required this.trashedCount,
    required this.trashedBytes,
    required this.failed,
    required this.spaces,
    required this.cancelled,
    required this.warnings,
  });
  int deletedCount;
  int deletedBytes;
  int trashedCount;
  int trashedBytes;
  List<FailedItem> failed;

  /// Satu baris per volume yang filenya dihapus.
  List<SpaceChange> spaces;

  /// Benar bila pengguna menolak dialog sampah Android.
  bool cancelled;
  List<String> warnings;
}

/// Tempat yang medianya masih dipakai aplikasi lain.
enum CopyPlace { normal, whatsapp, appFolder }

class DuplicateCopy {
  DuplicateCopy({
    required this.path,
    required this.modifiedMs,
    required this.kind,
    required this.place,
    required this.goesToTrash,
  });
  String path;
  int modifiedMs;
  StorageCategory kind;
  CopyPlace place;

  /// Terdaftar di galeri, jadi masuk sampah Android. Selain itu permanen.
  bool goesToTrash;
}

/// File berisi sama persis menurut SHA-256 seluruh isinya.
class DuplicateGroup {
  DuplicateGroup({required this.bytes, required this.copies});

  /// Ukuran satu salinan.
  int bytes;
  List<DuplicateCopy> copies;
}

class DuplicateResult {
  DuplicateResult({
    required this.groups,
    required this.totalGroups,
    required this.savableBytes,
    required this.filesRead,
    required this.unreadable,
    required this.durationMs,
    required this.volumes,
  });

  /// Paling hemat lebih dulu, dibatasi. [totalGroups] menghitung semuanya.
  List<DuplicateGroup> groups;
  int totalGroups;
  int savableBytes;
  int filesRead;
  int unreadable;
  int durationMs;

  /// Semua volume yang ikut dipindai.
  List<StorageVolumeInfo> volumes;
}

class DuplicatePlanItem {
  DuplicatePlanItem({
    required this.path,
    this.keptPath,
    required this.bytes,
    required this.goesToTrash,
    required this.place,
    this.volume,
    this.keptVolume,
  });
  String path;

  /// Null bila tidak ada salinan yang tersisa.
  String? keptPath;

  /// Null berarti memori internal.
  String? volume;
  String? keptVolume;
  int bytes;
  bool goesToTrash;
  CopyPlace place;
}

class DuplicatePlan {
  DuplicatePlan({required this.id, required this.items});
  int id;
  List<DuplicatePlanItem> items;
}

/// Ringkasan satu penghapusan. Semua angka dari pengukuran atau hasil nyata.
class ManagedApp {
  ManagedApp({
    required this.packageName,
    required this.label,
    required this.installed,
    required this.system,
    required this.updated,
    required this.enabled,
    required this.risk,
    required this.description,
    required this.neededBy,
    required this.needsOwnConsent,
    required this.sizeUnread,
    this.locked,
    this.sizeBytes,
    this.dataBytes,
  });
  String packageName;
  String label;

  /// Salah berarti dihapus untuk pengguna ini, tetapi masih ada di HP.
  bool installed;

  /// Aplikasi bawaan HP.
  bool system;

  /// Aplikasi bawaan yang pernah diperbarui.
  bool updated;
  bool enabled;
  AppRisk risk;

  /// Penjelasan asli dari daftar, berbahasa Inggris. Bisa kosong.
  String description;

  /// Nama aplikasi terpasang yang membutuhkannya menurut daftar.
  List<String> neededBy;

  /// Terpasang dan izinnya ada, tetapi ukurannya gagal dibaca.
  bool sizeUnread;

  /// Harus disetujui satu per satu.
  bool needsOwnConsent;

  /// Alasan tidak bisa dihapus. Null bila bisa.
  String? locked;

  /// Null bila tidak terukur.
  int? sizeBytes;

  /// Data dan cache, bagian yang ruangnya kembali untuk aplikasi bawaan.
  int? dataBytes;
}

class ManagedApps {
  ManagedApps({
    required this.apps,
    required this.listDate,
    required this.listSize,
  });
  List<ManagedApp> apps;

  /// Tanggal daftar keamanan, bentuk tahun-bulan-hari.
  String listDate;

  /// Nol bila daftarnya tidak terbaca.
  int listSize;
}

class AppActionItem {
  AppActionItem({
    required this.packageName,
    required this.label,
    required this.done,
    this.reason,
  });
  String packageName;
  String label;

  /// Diperiksa dari keadaan Android sesudah perintah, bukan dari balasannya.
  bool done;
  String? reason;
}

class AppActionReport {
  AppActionReport({required this.items, this.stopped});
  List<AppActionItem> items;

  /// Alasan berhenti di tengah, misalnya jalurnya terputus.
  String? stopped;
}

class HistorySummary {
  HistorySummary({
    required this.id,
    required this.source,
    required this.mode,
    required this.startedMs,
    required this.interrupted,
    required this.cacheIncluded,
    required this.cacheMeasured,
    required this.cacheFreedBytes,
    required this.cacheApps,
    required this.deletedCount,
    required this.deletedBytes,
    required this.trashedCount,
    required this.trashedBytes,
    required this.failedCount,
    required this.pendingCount,
    this.path,
    this.finishedMs,
    required this.spaces,
    this.cacheError,
  });
  int id;
  HistorySource source;
  CleanMode mode;
  int startedMs;

  /// Benar bila prosesnya berhenti sebelum hasilnya selesai dicatat.
  bool interrupted;
  bool cacheIncluded;

  /// Ukuran cache terbaca sebelum dan sesudahnya.
  bool cacheMeasured;

  /// Jumlah penyusutan dari aplikasi yang cachenya memang mengecil.
  int cacheFreedBytes;
  int cacheApps;
  int deletedCount;
  int deletedBytes;
  int trashedCount;
  int trashedBytes;
  int failedCount;

  /// File yang hasilnya tidak sempat dicatat.
  int pendingCount;
  ShellPath? path;
  int? finishedMs;

  /// Kosong bila tidak sempat diukur.
  List<SpaceChange> spaces;
  String? cacheError;
}

class HistoryApp {
  HistoryApp({
    required this.packageName,
    required this.label,
    required this.beforeBytes,
    this.afterBytes,
  });
  String packageName;
  String label;
  int beforeBytes;

  /// Null bila tidak sempat atau tidak bisa diukur.
  int? afterBytes;
}

class HistoryFile {
  HistoryFile({
    required this.path,
    required this.bytes,
    required this.outcome,
    this.reason,
    this.expiresMs,
    this.keptPath,
    this.volume,
    this.keptVolume,
  });
  String path;
  int bytes;
  FileOutcome outcome;
  String? reason;

  /// Kedaluwarsa sampah menurut MediaStore. Null bila tidak terbaca.
  int? expiresMs;

  /// Lokasi salinan yang disimpan, hanya untuk file duplikat.
  String? keptPath;

  /// Volume asal file. Null berarti memori internal.
  String? volume;
  String? keptVolume;
}

class HistoryEntry {
  HistoryEntry({
    required this.summary,
    required this.apps,
    required this.files,
    required this.omittedFiles,
  });
  HistorySummary summary;
  List<HistoryApp> apps;
  List<HistoryFile> files;

  /// Ikut dihitung di ringkasan, tetapi tidak dirinci karena batas ukuran.
  int omittedFiles;
}

class HistoryList {
  HistoryList({
    required this.entries,
    required this.unreadable,
    required this.maxEntries,
    required this.maxFiles,
  });

  /// Terbaru lebih dulu.
  List<HistorySummary> entries;
  int unreadable;
  int maxEntries;
  int maxFiles;
}

/// Satu inti CPU. Null berarti ditutup oleh HP.
class CpuCoreInfo {
  CpuCoreInfo({required this.index, this.maxKhz, this.type});
  int index;
  int? maxKhz;

  /// Nama inti, atau kodenya bila tidak dikenal.
  String? type;
}

class CameraInfo {
  CameraInfo({required this.front, required this.megapixels});
  bool front;
  double megapixels;
}

/// Keterangan HP yang tidak berubah selama layarnya terbuka. Null berarti ditutup oleh HP.
class DeviceDetails {
  DeviceDetails({
    required this.maker,
    required this.model,
    this.marketName,
    required this.chipCode,
    this.chipMaker,
    this.chipName,
    this.chipNm,
    required this.abi,
    required this.cores,
    this.gpuName,
    this.glVersion,
    this.advertisedRam,
    required this.widthPx,
    required this.heightPx,
    this.densityPpi,
    this.inches,
    required this.refreshRates,
    this.cameras,
    this.batteryCapacityMah,
    required this.accelerometer,
    required this.gyroscope,
    required this.compass,
    required this.light,
    required this.androidVersion,
    this.skin,
    required this.securityPatch,
    this.route,
    required this.rootDetected,
  });
  String maker;
  String model;
  String? marketName;
  String chipCode;
  String? chipMaker;
  String? chipName;
  int? chipNm;
  String abi;
  List<CpuCoreInfo> cores;
  String? gpuName;
  String? glVersion;

  /// Hanya diberikan Android 14 ke atas.
  int? advertisedRam;
  int widthPx;
  int heightPx;
  double? densityPpi;
  double? inches;
  List<double> refreshRates;

  /// Hanya yang dilaporkan Android; lensa tersembunyi bisa tidak tercantum.
  List<CameraInfo>? cameras;
  int? batteryCapacityMah;
  bool accelerometer;
  bool gyroscope;
  bool compass;
  bool light;
  String androidVersion;
  String? skin;

  /// Bentuk tahun-bulan-hari.
  String securityPatch;
  ShellPath? route;
  bool rootDetected;
}

class CpuLive {
  CpuLive({required this.khz, required this.thermalStatus, this.gpuLoad});

  /// Seurut dengan [DeviceDetails.cores]. Null bila intinya mati atau ditutup.
  List<int?> khz;

  /// Nilai `PowerManager.THERMAL_STATUS_*`.
  int thermalStatus;
  int? gpuLoad;
}

class MemoryLive {
  MemoryLive({
    required this.total,
    required this.available,
    required this.threshold,
    this.swapTotal,
    this.swapFree,
  });
  int total;
  int available;
  int threshold;
  int? swapTotal;
  int? swapFree;
}

enum PowerSource { ac, usb, wireless, dock }

class BatteryLive {
  BatteryLive({
    this.percent,
    this.tenthsCelsius,
    this.milliVolts,
    this.milliAmps,
    required this.charging,
    required this.plugged,
    required this.health,
    this.technology,
    this.cycles,
    this.source,
  });
  int? percent;
  int? tenthsCelsius;
  int? milliVolts;

  /// Positif saat diisi, negatif saat dipakai.
  int? milliAmps;
  bool charging;
  bool plugged;

  /// Nilai `BatteryManager.BATTERY_HEALTH_*`.
  int health;
  String? technology;
  int? cycles;

  /// Null bila tidak tersambung.
  PowerSource? source;
}

/// [counter] memakai penghitung muatan di HP, [current] menjumlahkan arus.
enum ChargeMethod { counter, current }

/// Satu pengisian yang sah, dihitung antara dua kenaikan persen.
class ChargeRun {
  ChargeRun({
    required this.endedMs,
    required this.fromPercent,
    required this.toPercent,
    required this.milliAmpHours,
    required this.method,
  });
  int endedMs;
  int fromPercent;
  int toPercent;
  int milliAmpHours;
  ChargeMethod method;
}

class ChargeRunning {
  ChargeRunning({required this.fromPercent, required this.percent});
  int fromPercent;
  int percent;
}

class BatteryHealth {
  BatteryHealth({
    this.designMah,
    required this.designChosen,
    this.capacityMah,
    required this.valid,
    required this.discarded,
    required this.runs,
    this.running,
    this.problem,
  });
  int? designMah;

  /// Diisi pengguna, bukan dibaca dari HP.
  bool designChosen;

  /// Null selama sesi yang sah kurang dari tiga.
  int? capacityMah;
  int valid;
  int discarded;

  /// Yang dipakai menghitung, terbaru lebih dulu, paling banyak sepuluh.
  List<ChargeRun> runs;
  ChargeRunning? running;

  /// Kenapa pengukuran terakhir tidak menghasilkan apa-apa.
  String? problem;
}

/// Catatan Android sendiri, dibaca lewat jalur pembersih.
class LearnedBattery {
  LearnedBattery({this.last, this.min, this.max, this.asleep = false});

  /// Jalurnya siap tetapi sedang padam, jadi baru dibaca bila pengguna meminta.
  bool asleep;
  int? last;
  int? min;
  int? max;
}

class DisplayLive {
  DisplayLive({required this.refreshRate, this.brightness, this.brightnessMax});
  double refreshRate;
  int? brightness;
  int? brightnessMax;
}

class SensorLive {
  SensorLive({this.x, this.y, this.z, this.lux});
  double? x;
  double? y;
  double? z;
  double? lux;
}

/// Hanya empat, ditambah [none] untuk game lain.
enum GameCategory { moba, shooter, racing, sport, none }

/// Langkah nyata satu sesi. Tidak pernah maju karena waktu animasi.
enum GamePhase {
  idle,

  /// Menyambungkan jalur pembersih.
  connecting,
  closing,
  setting,
  measuring,
  ready,
  playing,
  restoring,
}

/// [unsupported] dipastikan dengan membaca ulang dari Android.
enum GameModeResult { off, applied, unsupported }

class GameSettings {
  GameSettings({
    required this.category,
    required this.categoryChosen,
    required this.scale,
    required this.scaleChosen,
    required this.closeApps,
    required this.performance,
    required this.saverOff,
    required this.overlay,
  });
  GameCategory category;

  /// Dipilih pengguna, jadi mengalahkan daftar bawaan.
  bool categoryChosen;

  /// Ketajaman dalam persen: 100, 90, 80, atau 70.
  int scale;
  bool scaleChosen;
  bool closeApps;
  bool performance;
  bool saverOff;
  bool overlay;
}

class GameEntry {
  GameEntry({
    required this.packageName,
    required this.label,
    required this.settings,
    this.lastPlayedMs,
  });
  String packageName;
  String label;
  GameSettings settings;
  int? lastPlayedMs;
}

/// Aplikasi yang bisa dibuka, untuk dipilih sebagai game atau dijaga tetap hidup.
class GameApp {
  GameApp({
    required this.packageName,
    required this.label,
    required this.isGame,
    required this.selected,
    required this.fixed,
  });
  String packageName;
  String label;

  /// Android mencatatnya sebagai game.
  bool isGame;
  bool selected;

  /// Pilihannya tidak bisa diubah, misalnya aplikasi telepon.
  bool fixed;
}

class GameOverview {
  GameOverview({
    required this.games,
    required this.usageAccess,
    required this.shellReady,
    required this.overlayAllowed,
    this.restoreProblem,
  });
  List<GameEntry> games;
  bool usageAccess;
  bool shellReady;
  bool overlayAllowed;

  /// Setelan HP dari sesi lama yang belum kembali.
  String? restoreProblem;
}

enum FpsSpot { topLeft, topCenter, topRight, bottomLeft, bottomRight, dragged }

/// Tampilan FPS di atas game, sama untuk semua game.
class FpsLook {
  FpsLook({
    required this.size,
    required this.opacity,
    required this.temperature,
    required this.locked,
    required this.portrait,
    required this.landscape,
    this.portraitX,
    this.portraitY,
    this.landscapeX,
    this.landscapeY,
  });

  /// 0 kecil, 1 sedang, 2 besar.
  int size;

  /// Persen, 30 sampai 80.
  int opacity;
  bool temperature;

  /// Semua sentuhan tembus ke game, jadi tidak bisa digeser.
  bool locked;
  FpsSpot portrait;
  FpsSpot landscape;

  /// Hasil geseran terakhir, 0 sampai 1 dari ruang yang tersisa.
  double? portraitX;
  double? portraitY;
  double? landscapeX;
  double? landscapeY;
}

/// Keadaan sebelum mulai. Null berarti tidak terbaca.
class GameCheck {
  GameCheck({this.backgroundApps, this.performance, required this.freeRam});
  int? backgroundApps;
  bool? performance;
  int freeRam;
}

class GameStatus {
  GameStatus({
    required this.phase,
    this.packageName,
    required this.withMode,
    this.closedApps,
    this.mode,
    this.scale,
    this.ramBefore,
    this.ramAfter,
    this.fps,
    this.problem,
    this.routeFailed = false,
    this.report,
    this.gameRunning,
  });
  GamePhase phase;
  String? packageName;
  bool withMode;

  /// Yang prosesnya benar-benar hilang.
  int? closedApps;
  GameModeResult? mode;

  /// Ketajaman yang terbukti berlaku, atau null.
  int? scale;
  int? ramBefore;
  int? ramAfter;
  double? fps;
  String? problem;

  /// Masalahnya jalur pembersih yang tidak tersambung.
  bool routeFailed;

  /// Paket yang laporannya baru selesai.
  String? report;

  /// Apakah gamenya masih hidup saat sesi berakhir, atau null bila tidak terbaca.
  bool? gameRunning;
}

class GameReport {
  GameReport({
    required this.packageName,
    required this.withMode,
    required this.startedMs,
    required this.playedMs,
    required this.interrupted,
    this.averageFps,
    this.lowestFps,
    required this.fps,
    required this.pointMs,
    this.startTenthsCelsius,
    this.endTenthsCelsius,
    this.batteryUsed,
    this.notifications,
    this.closedApps,
    this.mode,
    this.scale,
    this.ramBefore,
    this.ramAfter,
  });
  String packageName;
  bool withMode;
  int startedMs;
  int playedMs;
  bool interrupted;
  double? averageFps;

  /// Titik terendah di [fps].
  double? lowestFps;

  /// Rata-rata tiap [pointMs] waktu main. Null bila tidak ada frame baru.
  List<double?> fps;
  int pointMs;
  int? startTenthsCelsius;
  int? endTenthsCelsius;

  /// Null bila HP sempat diisi.
  int? batteryUsed;
  int? notifications;
  int? closedApps;
  GameModeResult? mode;
  int? scale;
  int? ramBefore;
  int? ramAfter;
}

class GameReports {
  GameReports({this.withMode, this.withoutMode});
  GameReport? withMode;
  GameReport? withoutMode;
}

/// Keadaan Terminal ADB. [locked] berarti polanya perlu dibuka dulu.
class TerminalInfo {
  TerminalInfo({
    this.path,
    required this.root,
    required this.locked,
    required this.hasPattern,
    required this.protected,
    required this.noticeSeen,
    required this.textSize,
    required this.xiaomi,
    required this.history,
  });

  /// Jalur yang tersambung, atau yang akan dicoba pertama. Null bila belum ada.
  ShellPath? path;
  bool root;
  bool locked;
  bool hasPattern;
  bool protected;
  bool noticeSeen;
  int textSize;
  bool xiaomi;

  /// Terlama lebih dulu.
  List<String> history;
}

class TerminalCheck {
  TerminalCheck({
    required this.command,
    this.refusal,
    required this.risks,
    this.danger,
  });

  /// Yang akan benar-benar dijalankan, tanpa awalan adb shell.
  String command;
  String? refusal;

  /// Akibatnya, satu kalimat tiap isi. Kosong berarti tidak perlu ditanya.
  List<String> risks;

  /// Terisi bila mengenai aplikasi yang dikunci Manajer aplikasi.
  String? danger;
}

class TerminalStart {
  TerminalStart({
    this.problem,
    this.path,
    required this.root,
    required this.fresh,
  });

  /// Terisi bila perintahnya tidak dijalankan.
  String? problem;
  ShellPath? path;
  bool root;

  /// Sambungan lama putus, jadi folder kerja dan variabelnya mulai dari awal.
  bool fresh;
}

class TerminalPiece {
  TerminalPiece({required this.text, required this.error});
  String text;
  bool error;
}

class TerminalOutput {
  TerminalOutput({required this.run, required this.pieces, this.end});
  int run;
  List<TerminalPiece> pieces;
  TerminalEnd? end;
}

class TerminalEnd {
  TerminalEnd({
    this.exitCode,
    required this.stopped,
    required this.durationMs,
    this.folder,
    this.problem,
  });
  int? exitCode;
  bool stopped;
  int durationMs;
  String? folder;
  String? problem;
}

@HostApi()
abstract class CleanerHostApi {
  @async
  PermissionStatus permissions();

  /// Nama dan nomor versi dari paket yang terpasang.
  String appVersion();

  void openUsageAccess();
  void openAllFilesAccess();
  void openShizuku();
  void openAppInfo(String packageName);

  @async
  bool requestShizuku();

  bool isReviewApproved();
  void setReviewApproved();

  Look look();
  void saveLook(Look look);

  bool isWelcomeSeen();
  void setWelcomeSeen();

  CleanMode cleanMode();

  /// Null bila berhasil, selain itu alasannya. Mode Lengkap ditolak bila
  /// [understood] salah, dan mode tidak bisa berubah selama menghapus.
  String? setCleanMode(CleanMode mode, bool understood);

  @async
  HistoryList history();

  /// Null bila catatannya sudah tidak ada atau rusak.
  @async
  HistoryEntry? historyEntry(int id);

  /// Hanya menghapus catatannya. Null bila berhasil.
  @async
  String? clearHistory();

  @async
  ScanResult scan(bool startedByUser);

  void setPathChoice(PathChoice choice);

  /// Hanya menanyakan identitas proses. Tidak menghapus apa pun.
  @async
  ConnectionTest testConnection();

  /// Menunggu kode lewat notifikasi. Salah bila notifikasi tidak diizinkan.
  @async
  bool startPairing();
  void openWirelessDebugging();

  /// Null bila berhasil, selain itu alasannya. [connectPort] nol berarti dicari.
  @async
  String? pairManually(int port, String code, int connectPort);

  @async
  String? setAutoConnect(bool enabled);

  @async
  String? setRootApproved(bool approved);

  @async
  CleanResult clean(CleanRequest request);

  /// Hasil pembersihan terakhir yang tersimpan di HP, bila ada.
  @async
  CleanResult? lastResult();

  /// Penyimpanan yang sedang terpasang, memori internal lebih dulu.
  @async
  List<StorageVolumeInfo> volumes();

  /// Null bila dibatalkan. [root] harus salah satu dari [volumes].
  @async
  StorageOverview? analyzeStorage(String root);
  void cancelAnalysis();
  List<AppUsage> appUsage();

  /// Isi satu folder dari analisis terakhir. [category] menyaring isinya.
  @async
  List<StorageItem> listFolder(String path, StorageCategory? category);

  @async
  List<StorageItem> largestFiles(String root, int limit);

  @async
  DeletePlan planDelete(List<String> paths, StorageCategory? category);

  @async
  DeleteReport runDelete(int planId);

  /// Null bila dibatalkan. [fresh] salah memakai hasil analisis bila ada.
  @async
  DuplicateResult? findDuplicates(bool fresh);

  /// Hasil terakhir tanpa yang sudah dihapus.
  @async
  DuplicateResult currentDuplicates();

  /// Ditolak bila ada kelompok yang semua salinannya dipilih, kecuali kelompok
  /// yang salah satu lokasinya ada di [emptied]: itu disetujui satu per satu.
  @async
  DuplicatePlan planDuplicates(List<String> paths, List<String> emptied);

  @async
  DeleteReport runDuplicates(int planId);

  /// Semua aplikasi, termasuk bawaan yang sudah dihapus untuk pengguna ini.
  @async
  ManagedApps managedApps();

  /// PNG kecil, atau null.
  @async
  Uint8List? appIcon(String packageName);

  /// Debugging nirkabel hanya boleh dinyalakan bila [startedByUser].
  @async
  AccessOverview appAccess(bool startedByUser);

  /// Semua perubahan izin: null bila terbukti berlaku, selain itu alasannya.
  @async
  String? setAppStart(String packageName, bool allowed);
  @async
  String? setAppNetwork(String packageName, NetworkMode mode);

  /// Memasang lagi pilihan jaringan yang hilang setelah HP dinyalakan ulang.
  @async
  String? reapplyNetwork();
  @async
  String? setAppHidden(String packageName, bool hidden);

  /// Menampilkan lagi semua yang disembunyikan dari sini.
  @async
  String? showAllHidden();

  /// Menampilkan lagi lalu membuka aplikasinya.
  @async
  String? openHiddenApp(String packageName);

  /// Salah bila HP ini tidak punya halaman autostart yang dikenal.
  bool openStartPage();

  @async
  LoadOverview appLoads(bool startedByUser);
  @async
  StopReport stopApp(String packageName);

  /// Mematikan pemicu menyalanya, menghentikan sekali, lalu memeriksa lagi.
  @async
  StopReport stopForGood(String packageName);

  /// Mengembalikan pemicu seperti sebelum dicegah.
  @async
  String? allowRestart(String packageName);

  @async
  LockOverview lockOverview();

  /// Benar bila pengguna lolos pemeriksaannya.
  @async
  bool lockAsk(LockAsk ask);

  /// Perubahan kunci: null bila berhasil. Ditolak bila kuncinya belum dibuka.
  @async
  String? setAppLocked(String packageName, bool locked);
  String? setLockEnabled(bool enabled);
  String? setLockOptions(bool useFingerprint, LockDelay delay);
  String? removeLockPattern();
  @async
  void openLockSetting(LockNeed need);

  /// [consented] berisi paket berisiko yang disetujui satu per satu.
  @async
  AppActionReport removeApps(List<String> packages, List<String> consented);

  @async
  AppActionReport restoreApps(List<String> packages);

  /// JPEG kecil untuk foto dan video, atau null.
  @async
  Uint8List? preview(String path, int size);

  /// Null bila terbuka di aplikasi lain, selain itu alasannya.
  String? openFile(String path);

  /// Hanya alamat di halaman Dukung pengembang. Salah bila tidak bisa dibuka.
  bool openLink(String address);

  @async
  DeviceDetails deviceDetails();

  @async
  CpuLive cpuLive();
  MemoryLive memoryLive();
  BatteryLive batteryLive();
  DisplayLive displayLive();
  BatteryHealth batteryHealth();

  /// Null kembali ke nilai dari HP.
  BatteryHealth setDesignCapacity(int? milliAmpHours);

  /// Null bila mulai, selain itu alasannya.
  @async
  String? startCharge();
  void stopCharge();
  BatteryHealth clearCharges();

  /// Null bila tidak ada jalur, atau Android tidak mencatatnya.
  @async
  LearnedBattery? learnedCapacity(bool startedByUser);
  int uptimeMs();

  @async
  GameOverview gameOverview();

  /// Semua aplikasi yang bisa dibuka, game lebih dulu.
  @async
  List<GameApp> gameChoices();
  void setGame(String packageName, bool selected);
  GameSettings saveGameSettings(String packageName, GameSettings settings);

  /// Aplikasi yang tidak pernah ditutup, dan yang bisa ditambahkan.
  @async
  List<GameApp> keptApps();
  void setKept(String packageName, bool kept);

  /// Hanya membaca, tanpa menyalakan debugging nirkabel.
  @async
  GameCheck gameCheck(String packageName);

  /// Null bila mulai, selain itu alasannya. [withMode] salah hanya mengukur.
  /// [resume] melanjutkan game yang masih hidup tanpa menutupnya dulu.
  @async
  String? startGame(String packageName, bool withMode, bool resume);

  /// Akhir sesi yang hasilnya belum ditampilkan, sekali saja. Menunggu bila
  /// sesinya sedang diakhiri.
  @async
  GameStatus? finishedGame();
  bool openGame();
  void endGame();

  @async
  GameReports gameReports(String packageName);
  void openOverlaySettings();
  FpsLook fpsLook();

  /// Langsung berlaku pada tampilan yang sedang menyala.
  FpsLook saveFpsLook(FpsLook look);
  FpsLook resetFpsLook();

  /// Gambar PNG tembus pandang dari kode yang menggambar tampilan aslinya.
  Uint8List fpsPreview(FpsLook look, double fps, int tenthsCelsius);

  /// Null bila setelan HP dari sesi lama sudah kembali.
  @async
  String? retryGameRestore();

  /// Selama terbuka, debugging nirkabel tidak dimatikan. Belum menyambung apa pun.
  @async
  TerminalInfo openTerminal();
  void closeTerminal();

  @async
  TerminalCheck checkTerminal(String text);

  /// Kecepatan animasi sebelum dimatikan dari sini: jendela, perpindahan, animator.
  List<String> terminalAnimation();

  /// Diperiksa ulang di sini. Yang berisiko ditolak bila belum [confirmed].
  @async
  TerminalStart runTerminal(int run, String text, bool confirmed);
  void stopTerminal();
  void acceptTerminalNotice();
  void clearTerminalHistory();
  void setTerminalTextSize(int size);
  String? setTerminalProtected(bool protected);
  void shareText(String text);

  @asyncCallback
  Stream<TerminalOutput> terminalOutput();

  @asyncCallback
  Stream<WorkProgress> progress();

  @asyncCallback
  Stream<GameStatus> gameStatus();

  @asyncCallback
  Stream<AnalyzeProgress> analyzeProgress();

  @asyncCallback
  Stream<DeleteProgress> deleteProgress();

  /// Kabar bahwa ada penyimpanan yang dipasang atau dilepas.
  @asyncCallback
  Stream<bool> volumeChanges();

  /// Sensor hanya menyala selama ada yang mendengarkan.
  @asyncCallback
  Stream<SensorLive> sensors();
}
