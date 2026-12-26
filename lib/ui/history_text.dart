import '../data/cleaner_repository.dart';
import '../util/format.dart';

/// Kalimat Riwayat. Hanya menyebut terhapus bila memang tercatat terhapus.
extension HistoryText on HistorySummary {
  int get _files => deletedCount + trashedCount + failedCount + pendingCount;

  String get title => source == HistorySource.analyzer
      ? 'Analisis penyimpanan'
      : source == HistorySource.duplicates
      ? 'File duplikat'
      : !cacheIncluded
      ? 'File sisa'
      : _files > 0
      ? 'Cache dan file sisa'
      : 'Cache aplikasi';

  bool get running => !interrupted && finishedMs == null;

  /// Yang sudah hilang dari penyimpanan; sampah Android belum termasuk.
  int get removedBytes => cacheFreedBytes + deletedBytes;

  /// Ukuran untuk baris daftar: sampah hanya dipakai bila tidak ada yang lain.
  int get shownBytes => removedBytes > 0 ? removedBytes : trashedBytes;

  List<String> get lines => [
    if (interrupted)
      'Terputus, hasil tidak lengkap'
    else if (running)
      'Sedang berjalan',
    if (cacheMeasured)
      cacheApps > 0
          ? 'Cache $cacheApps aplikasi berkurang ${formatBytes(cacheFreedBytes)}'
          : 'Tidak ada cache yang mengecil'
    else if (cacheIncluded && !interrupted && !running)
      'Perubahan cache tidak terukur',
    if (deletedCount > 0)
      '$deletedCount file dihapus permanen, ${formatBytes(deletedBytes)}',
    if (trashedCount > 0)
      '$trashedCount file masuk sampah Android, ${formatBytes(trashedBytes)}',
    if (failedCount > 0) '$failedCount file gagal dihapus',
    if (pendingCount > 0) '$pendingCount file tidak tercatat hasilnya',
  ];
}

String modeName(CleanMode mode) =>
    mode == CleanMode.full ? 'Lengkap' : 'Hanya cache';

/// Perubahan cache satu aplikasi, dan benar bila cachenya memang mengecil.
({String text, bool shrunk}) appChange(HistoryApp app) {
  final before = formatBytes(app.beforeBytes);
  final after = app.afterBytes;
  if (after == null) {
    return (text: 'Sebelumnya $before, hasil tidak terukur', shrunk: false);
  }
  final now = formatBytes(after);
  if (after < app.beforeBytes) {
    return now == before
        ? (
            text:
                'Berkurang ${formatBytes(app.beforeBytes - after)} dari $before',
            shrunk: true,
          )
        : (text: 'Cache dari $before menjadi $now', shrunk: true);
  }
  return after == app.beforeBytes
      ? (text: 'Tidak berubah, $before', shrunk: false)
      : (text: 'Tidak mengecil, sekarang $now', shrunk: false);
}

String fileOutcome(HistoryFile file) => switch (file.outcome) {
  FileOutcome.deleted => 'Dihapus permanen',
  FileOutcome.trashed =>
    file.expiresMs == null
        ? 'Di sampah Android'
        : 'Di sampah Android sampai ${formatDay(file.expiresMs!)}',
  FileOutcome.failed => 'Gagal dihapus: ${file.reason ?? 'tanpa alasan'}',
  FileOutcome.skipped => 'Tidak dihapus: ${file.reason ?? 'dibatalkan'}',
  FileOutcome.pending => 'Hasil tidak tercatat',
};
