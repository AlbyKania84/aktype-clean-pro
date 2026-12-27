import 'package:material_ui/material_ui.dart';

import '../device/device_text.dart';
import '../theme.dart';
import 'battery_text.dart';

/// Arus selama semenit terakhir, satu titik tiap detik. Titik terbaru di kanan.
class CurrentChart extends StatelessWidget {
  const CurrentChart({required this.values, super.key});
  static const seconds = 60;

  /// Paling banyak [seconds] + 1 titik; null berarti saat itu tidak terbaca.
  final List<int?> values;

  @override
  Widget build(BuildContext context) {
    final known = values.nonNulls.toList();
    final low = known.reduce((a, b) => a < b ? a : b);
    final high = known.reduce((a, b) => a > b ? a : b);
    final range = low == high
        ? '${decimal(low, 0)} mA'
        : '${decimal(low, 0)} sampai ${decimal(high, 0)} mA';
    final small = Theme.of(context).textTheme.bodyMedium;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          children: [
            Text('60 detik terakhir', style: small),
            Text(
              range,
              style: small?.copyWith(
                color: Neon.text,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Semantics(
          image: true,
          label: 'Grafik arus 60 detik terakhir, $range',
          child: CustomPaint(
            key: const Key('grafik arus'),
            size: const Size(double.infinity, 150),
            painter: _Painter(values, chartRange(known)),
          ),
        ),
      ],
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.values, this.range);
  final List<int?> values;
  final (int, int) range;

  static const _left = 48.0;
  static const _top = 10.0;
  static const _bottom = 126.0;

  @override
  void paint(Canvas canvas, Size size) {
    final (low, high) = range;
    double y(int value) =>
        _bottom - (value - low) / (high - low) * (_bottom - _top);
    double x(int index) =>
        size.width -
        6 -
        (values.length - 1 - index) /
            CurrentChart.seconds *
            (size.width - 6 - _left);
    for (final value in {low, 0, high}) {
      canvas.drawLine(
        Offset(_left, y(value)),
        Offset(size.width, y(value)),
        Paint()..color = value == 0 ? Neon.textSoft : Neon.line,
      );
      _text(canvas, decimal(value, 0), Offset(0, y(value) - 8));
    }
    _text(canvas, '60 detik lalu', const Offset(_left, _bottom + 6));
    _text(canvas, 'sekarang', Offset(size.width, _bottom + 6), end: true);

    final path = Path();
    var joined = false;
    for (final (i, value) in values.indexed) {
      if (value == null) {
        joined = false;
        continue;
      }
      joined ? path.lineTo(x(i), y(value)) : path.moveTo(x(i), y(value));
      joined = true;
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = Neon.cyan
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    final now = values.last;
    if (now == null) return;
    canvas.drawCircle(
      Offset(x(values.length - 1), y(now)),
      4,
      Paint()..color = Neon.cyan,
    );
  }

  void _text(Canvas canvas, String text, Offset at, {bool end = false}) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          fontFamily: 'Manrope',
          fontSize: 12,
          color: Neon.textSoft,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter
      ..paint(canvas, end ? at - Offset(painter.width, 0) : at)
      ..dispose();
  }

  @override
  bool shouldRepaint(_Painter old) => true;
}
