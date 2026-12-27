import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../../util/format.dart';
import '../theme.dart';

/// Ditulis apa adanya bila HP menutup nilainya. Tidak pernah diganti perkiraan.
const refused = 'Tidak dibuka oleh HP ini';

String decimal(num value, int digits) {
  // Tambahan kecil supaya 2,05 dibulatkan ke atas walau tersimpan sebagai 2,0499….
  final text = (value + value.sign * 1e-9).toStringAsFixed(digits);
  // Hindari "-0,0" untuk angka yang dibulatkan ke nol.
  final zero = double.parse(text) == 0;
  return (zero ? text.replaceFirst('-', '') : text)
      .replaceFirst('-', '−')
      .replaceFirst('.', ',');
}

String gigabytes(int bytes) => decimal(bytes / 1e9, 1);

/// Inti dengan kecepatan tertinggi yang sama.
class CoreGroup {
  CoreGroup(this.maxKhz, this.cores, this.name, this.color);
  final int? maxKhz;
  final List<CpuCoreInfo> cores;
  final String name;
  final Color color;

  String describe() {
    final types = {for (final core in cores) ?core.type};
    final speed = maxKhz == null
        ? 'kecepatan tidak dibuka'
        : '${decimal(maxKhz! / 1e6, 2)} GHz';
    return types.isEmpty
        ? '${cores.length} inti, $speed'
        : '${cores.length} × ${types.join(' dan ')}, $speed';
  }
}

/// Dikelompokkan dari kecepatan tertinggi tiap inti, yang kencang lebih dulu.
List<CoreGroup> coreGroups(List<CpuCoreInfo> cores) {
  final speeds = {for (final core in cores) ?core.maxKhz}.toList()
    ..sort((a, b) => b.compareTo(a));
  final names = switch (speeds.length) {
    1 => ['Inti'],
    2 => ['Inti kencang', 'Inti hemat daya'],
    3 => ['Inti tercepat', 'Inti kencang', 'Inti hemat daya'],
    _ => [for (var i = 0; i < speeds.length; i++) 'Kelompok inti ${i + 1}'],
  };
  final colors = speeds.length == 1
      ? [Neon.cyan]
      : [
          for (var i = 0; i < speeds.length; i++)
            i == 0
                ? Neon.magenta
                : i == speeds.length - 1
                ? Neon.cyan
                : Neon.violet,
        ];
  final unread = cores.where((core) => core.maxKhz == null).toList();
  return [
    for (final (i, speed) in speeds.indexed)
      CoreGroup(
        speed,
        cores.where((core) => core.maxKhz == speed).toList(),
        names[i],
        colors[i],
      ),
    if (unread.isNotEmpty)
      CoreGroup(null, unread, speeds.isEmpty ? 'Inti' : 'Inti lain', Neon.blue),
  ];
}

String thermalText(int status) => switch (status) {
  0 => 'Normal',
  1 => 'Hangat, belum dibatasi',
  2 => 'Panas, mulai dibatasi',
  3 => 'Sangat panas, dibatasi',
  4 => 'Kritis',
  5 => 'Darurat',
  6 => 'HP akan mati',
  _ => refused,
};

String? healthText(int health) => switch (health) {
  2 => 'Baik',
  3 => 'Terlalu panas',
  4 => 'Rusak',
  5 => 'Tegangan berlebih',
  6 => 'Bermasalah',
  7 => 'Terlalu dingin',
  _ => null,
};

String uptimeText(int milliseconds) {
  final minutes = milliseconds ~/ 60000;
  final hours = minutes ~/ 60;
  final days = hours ~/ 24;
  if (days > 0) return '$days hari ${hours % 24} jam';
  if (hours > 0) return '$hours jam ${minutes % 60} menit';
  return '$minutes menit';
}

String patchText(String date) {
  final day = DateTime.tryParse(date);
  return day == null ? date : formatDay(day.millisecondsSinceEpoch);
}

/// RAM yang tertulis di kotak HP, dalam satuan yang dipakai pembuatnya.
String ramText(int bytes) {
  const gib = 1 << 30;
  return bytes % gib == 0 ? '${bytes ~/ gib} GB' : '${gigabytes(bytes)} GB';
}

String cameraText(Iterable<CameraInfo> cameras) => cameras.isEmpty
    ? 'Tidak ada'
    : '${cameras.map((c) => c.megapixels < 1 ? decimal(c.megapixels, 1) : '${c.megapixels.round()}').join(' + ')} MP';

/// Satu baris nama dan nilai. [value] null berarti ditutup oleh HP.
class InfoLine extends StatelessWidget {
  const InfoLine({required this.label, required this.value, super.key});
  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Container(
      constraints: const BoxConstraints(minHeight: 46),
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Neon.line)),
      ),
      child: Row(
        children: [
          Flexible(
            flex: 4,
            fit: FlexFit.tight,
            child: Text(
              label,
              style: const TextStyle(fontSize: 15, color: Neon.textSoft),
            ),
          ),
          const SizedBox(width: 16),
          Flexible(
            flex: 5,
            fit: FlexFit.tight,
            child: Text(
              value ?? refused,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: value == null ? Neon.warning : Neon.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
