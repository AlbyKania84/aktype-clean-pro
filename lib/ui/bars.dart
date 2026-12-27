import 'package:material_ui/material_ui.dart';

import '../util/format.dart';
import 'breakdown.dart';
import 'theme.dart';

/// Bar neon sebanding dengan [value] terhadap [largest].
class NeonBar extends StatelessWidget {
  const NeonBar({
    required this.value,
    required this.largest,
    this.colors,
    this.height = 6,
    super.key,
  });

  final int value;
  final int largest;
  final List<Color>? colors;
  final double height;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(double.infinity, height),
    painter: _BarPainter(
      fill: largest <= 0 ? 0 : (value / largest).clamp(0.0, 1.0),
      split: 1,
      colors: colors ?? [Neon.magenta, Neon.orange],
      rest: (colors ?? [Neon.orange]).last,
    ),
  );
}

/// Bar dua bagian: cyan yang dibebaskan, magenta yang tersisa.
/// Saat [showAfter] salah seluruhnya masih magenta, seperti sebelum dibersihkan.
class ChangeBar extends StatelessWidget {
  const ChangeBar({
    required this.change,
    required this.largest,
    this.showAfter = true,
    this.height = 6,
    super.key,
  });

  final Change change;
  final int largest;
  final bool showAfter;
  final double height;

  @override
  Widget build(BuildContext context) {
    final total = change.largest;
    final freed = total == 0 ? 0.0 : change.freed / total;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: showAfter ? freed : 0),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, split, _) => CustomPaint(
        size: Size(double.infinity, height),
        painter: _BarPainter(
          fill: largest <= 0 ? 0 : (total / largest).clamp(0.0, 1.0),
          split: split,
          colors: [Neon.cyan, Neon.cyan],
          rest: Neon.magenta,
        ),
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  const _BarPainter({
    required this.fill,
    required this.split,
    required this.colors,
    required this.rest,
  });

  final double fill;
  final double split;
  final List<Color> colors;
  final Color rest;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = Radius.circular(size.height / 2);
    RRect bar(double from, double to) =>
        RRect.fromLTRBR(from, 0, to, size.height, radius);
    canvas.drawRRect(bar(0, size.width), Paint()..color = Neon.line);
    if (fill == 0) return;

    // Item sangat kecil tetap terlihat sebagai titik.
    final width = (size.width * fill).clamp(size.height, size.width);
    final whole = bar(0, width);
    final glow = Paint()
      ..color = (split > 0.5 ? colors.first : rest).withValues(alpha: 0.22);
    canvas.drawRRect(whole.inflate(3), glow);
    canvas.save();
    canvas.clipRRect(whole);
    canvas.drawRect(whole.outerRect, Paint()..color = rest);
    final edge = width * split;
    if (edge > 0) {
      final rect = Rect.fromLTWH(0, 0, edge, size.height);
      canvas.drawRect(
        rect,
        Paint()..shader = LinearGradient(colors: colors).createShader(rect),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.fill != fill || old.split != split || old.rest != rest;
}

/// Baris rincian: nama, ukuran, keterangan, bar, dan panah buka.
class BreakdownRow extends StatelessWidget {
  const BreakdownRow({
    required this.title,
    required this.value,
    required this.bar,
    this.detail,
    this.leading,
    this.trailing,
    this.child = false,
    this.expanded,
    this.onTap,
    super.key,
  });

  final String title;
  final String value;
  final Widget bar;
  final String? detail;
  final Widget? leading;
  final Widget? trailing;

  /// Baris di dalam baris lain: menjorok dan lebih kecil.
  final bool child;

  /// Null bila baris tidak bisa dibuka.
  final bool? expanded;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final titleStyle = child
        ? text.bodyMedium?.copyWith(color: Neon.text)
        : text.bodyLarge;
    return Semantics(
      expanded: expanded,
      button: onTap != null,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            (child ? 40 : 20) - (leading == null ? 0 : 12),
            child ? 8 : 12,
            20,
            child ? 8 : 12,
          ),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 4)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: titleStyle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 12),
                        // Nilai panjang di layar sempit turun baris, tidak keluar layar.
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.sizeOf(context).width * 0.45,
                          ),
                          child: Text(
                            value,
                            textAlign: TextAlign.end,
                            style: child
                                ? text.bodyMedium
                                : text.titleMedium?.copyWith(fontSize: 16),
                          ),
                        ),
                      ],
                    ),
                    if (detail != null) Text(detail!, style: text.bodyMedium),
                    const SizedBox(height: 8),
                    bar,
                  ],
                ),
              ),
              SizedBox(
                width: 32,
                child:
                    trailing ??
                    (expanded == null
                        ? null
                        : AnimatedRotation(
                            turns: expanded! ? 0.5 : 0,
                            duration: const Duration(milliseconds: 180),
                            child: Icon(
                              Icons.expand_more,
                              color: Neon.textSoft,
                            ),
                          )),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Baris sebelum/sesudah yang dipakai di Hasil dan di rincian lengkapnya.
class ChangeRow extends StatelessWidget {
  const ChangeRow({
    required this.change,
    required this.largest,
    this.showAfter = true,
    this.child = false,
    this.trailing,
    this.expanded,
    this.onTap,
    super.key,
  });

  final Change change;
  final int largest;
  final bool showAfter;
  final bool child;
  final Widget? trailing;
  final bool? expanded;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final sizes =
        '${formatBytes(change.before)} menjadi ${formatBytes(change.after)}';
    return BreakdownRow(
      title: change.title,
      detail: change.outcome != null
          ? change.detail
          : change.detail == null
          ? sizes
          : '$sizes\n${change.detail}',
      value:
          change.outcome ??
          (change.freed > 0 ? '−${formatBytes(change.freed)}' : 'tetap'),
      bar: ChangeBar(change: change, largest: largest, showAfter: showAfter),
      child: child,
      trailing: trailing,
      expanded: expanded,
      onTap: onTap,
    );
  }
}
