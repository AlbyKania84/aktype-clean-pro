import '../../data/cleaner_repository.dart';

/// Kelompok proses inti Android dari sisi Kotlin.
const systemGroup = 'android';

/// 0 RAM, 1 CPU, 2 layanan.
List<AppLoad> sortLoads(List<AppLoad> apps, int by) => [...apps]
  ..sort((a, b) {
    final first = switch (by) {
      1 => (b.cpuPercent ?? 0).compareTo(a.cpuPercent ?? 0),
      2 => (b.services?.length ?? -1).compareTo(a.services?.length ?? -1),
      _ => 0,
    };
    return first != 0 ? first : b.ownBytes.compareTo(a.ownBytes);
  });

/// Bagian sistem dihitung dari sisanya, jadi memori bersama tidak terhitung dua kali.
({int apps, int system}) memoryParts(LoadOverview load) {
  final used = load.totalBytes - load.freeBytes;
  final apps = load.apps
      .where((app) => app.packageName != systemGroup)
      .fold(0, (sum, app) => sum + app.ownBytes)
      .clamp(0, used);
  return (apps: apps, system: used - apps);
}

String cpuText(double? percent) => percent == null
    ? 'menghitung'
    : '${percent.toStringAsFixed(1).replaceAll('.', ',')}%';

String runningTime(int ms) {
  final minutes = ms ~/ 60000;
  if (minutes < 1) return 'kurang dari 1 menit';
  final hours = minutes ~/ 60;
  if (hours == 0) return '$minutes menit';
  if (hours >= 24) return '${hours ~/ 24} hari ${hours % 24} jam';
  return '$hours jam ${minutes % 60} menit';
}
