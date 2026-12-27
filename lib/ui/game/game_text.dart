import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../../util/format.dart';
import '../device/device_text.dart';
import '../theme.dart';

extension GameCategoryText on GameCategory {
  String get label => switch (this) {
    GameCategory.moba => 'MOBA',
    GameCategory.shooter => 'Shooter',
    GameCategory.racing => 'Racing',
    GameCategory.sport => 'Sport',
    GameCategory.none => 'Tanpa kategori',
  };

  String get detail => switch (this) {
    GameCategory.moba => 'Pertarungan tim. Awalnya gambar asli',
    GameCategory.shooter =>
      'Tembak-menembak, termasuk battle royale. Awalnya 80%',
    GameCategory.racing => 'Balapan. Awalnya 90%',
    GameCategory.sport => 'Olahraga. Awalnya 90%',
    GameCategory.none => 'Game lain. Awalnya gambar asli',
  };
}

const sharpnessSteps = [100, 90, 80, 70];

String sharpnessName(int percent) => percent == 100 ? 'Asli' : '$percent%';

String sharpnessNote(int percent) => switch (percent) {
  100 => 'Gambar asli, beban GPU tidak dikurangi.',
  90 =>
    'Hampir tidak terlihat bedanya, beban GPU sedikit turun. Berlaku jika '
        'game mendukung.',
  80 => 'Sedikit kurang tajam, beban GPU turun. Berlaku jika game mendukung.',
  _ =>
    'Terlihat kurang tajam, beban GPU paling ringan. Berlaku jika game '
        'mendukung.',
};

String modeResultText(GameModeResult? result, int? scale) => switch (result) {
  GameModeResult.applied =>
    'Performa, gambar ${scale == null || scale == 100 ? 'asli' : '$scale%'}',
  GameModeResult.unsupported => 'Tidak didukung game ini',
  _ => 'Tidak diubah',
};

String playedText(int milliseconds) => milliseconds < 60000
    ? '${milliseconds ~/ 1000} detik'
    : uptimeText(milliseconds);

String lastPlayedText(int? milliseconds) {
  if (milliseconds == null) return 'Belum pernah diukur';
  final now = DateTime.now();
  final then = DateTime.fromMillisecondsSinceEpoch(milliseconds);
  final days = DateTime(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime(then.year, then.month, then.day)).inDays;
  return switch (days) {
    0 => 'Terakhir main hari ini',
    1 => 'Terakhir main kemarin',
    _ => 'Terakhir main ${formatDay(milliseconds)}',
  };
}

String changeText(num? from, num? to, double unit, int digits, String name) {
  if (from == null && to == null) return refused;
  String text(num value) => decimal(value / unit, digits);
  if (from == null || to == null) return '${text(from ?? to!)} $name';
  return '${text(from)} → ${text(to)} $name';
}

String ramChange(int? before, int? after) =>
    changeText(before, after, 1e9, 1, 'GB');

/// Batas atas sumbu FPS: kecepatan layar yang umum, dan tidak pernah di bawah 60.
double chartTop(List<double?> fps) {
  final highest = fps.nonNulls.fold(0.0, math.max);
  // Pengukuran bisa sedikit melewati kecepatan layarnya.
  for (final top in const [60.0, 90.0, 120.0, 144.0, 240.0]) {
    if (highest <= top + 0.5) return top;
  }
  return highest;
}

/// Isi layar yang tidak melebar berlebihan di tablet dan HP lipat.
class GameBody extends StatelessWidget {
  const GameBody({required this.child, this.behindBar = false, super.key});
  final Widget child;

  /// Untuk daftar yang lewat di balik bilah navigasi dan memberi jarak sendiri.
  final bool behindBar;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    bottom: !behindBar,
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: child,
      ),
    ),
  );
}

/// Pilihan berbingkai untuk kategori dan ketajaman.
class GameChip extends StatelessWidget {
  const GameChip({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    enabled: onTap != null,
    child: Material(
      color: selected
          ? Color.alphaBlend(Neon.violet.withValues(alpha: 0.18), Neon.ink)
          : Neon.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: selected ? Neon.violet : Neon.line, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 50, minWidth: 72),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: onTap == null ? Neon.textSoft : Neon.text,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Baris saklar dengan penjelasan.
class GameSwitch extends StatelessWidget {
  const GameSwitch({
    required this.title,
    required this.detail,
    required this.value,
    required this.onChanged,
    super.key,
  });
  final String title;
  final String detail;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: Neon.line)),
    ),
    child: SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title, style: Theme.of(context).textTheme.bodyLarge),
      subtitle: Text(detail, style: Theme.of(context).textTheme.bodyMedium),
      activeThumbColor: Neon.cyan,
      activeTrackColor: Neon.cyan.withValues(alpha: 0.2),
      inactiveThumbColor: Neon.textSoft,
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? Neon.cyan : Neon.textSoft,
      ),
      value: value,
      onChanged: onChanged,
    ),
  );
}

/// Baris yang membuka halaman tampilan FPS.
class FpsLookRow extends StatelessWidget {
  const FpsLookRow({
    required this.on,
    required this.allowed,
    required this.onTap,
    super.key,
  });
  final bool on;
  final bool allowed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Row(
      children: [
        Expanded(
          child: InfoLine(
            label: 'Tampilan FPS',
            value: !on
                ? 'Mati'
                : allowed
                ? 'Menyala'
                : 'Menunggu izin',
          ),
        ),
        const Icon(Icons.chevron_right, color: Neon.textSoft),
      ],
    ),
  );
}
