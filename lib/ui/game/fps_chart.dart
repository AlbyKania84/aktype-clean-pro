import 'package:material_ui/material_ui.dart';

import '../device/device_text.dart';
import '../theme.dart';
import 'game_text.dart';

/// Satu garis FPS. Sentuh untuk membaca satu titik; garis putus di tempat yang
/// tidak punya frame baru.
class FpsChart extends StatefulWidget {
  const FpsChart({
    required this.fps,
    required this.pointMs,
    required this.playedMs,
    required this.lowest,
    super.key,
  });
  final List<double?> fps;
  final int pointMs;
  final int playedMs;
  final double lowest;

  @override
  State<FpsChart> createState() => _FpsChartState();
}

class _FpsChartState extends State<FpsChart> {
  int? _read;

  void _touch(Offset at, double width) {
    final area = _Area(width, widget.fps.length);
    setState(() => _read = area.index(at.dx));
  }

  String _reading() {
    final index = _read;
    if (index == null) return 'Terendah ${widget.lowest.round()} FPS';
    final value = widget.fps[index];
    final time = index * widget.pointMs;
    final when = widget.playedMs < 120000
        ? 'Detik ${time ~/ 1000}'
        : 'Menit ${time ~/ 60000}';
    return '$when: ${value == null ? 'tidak ada frame baru' : '${value.round()} FPS'}';
  }

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodyMedium;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          children: [
            Text('FPS selama main', style: small),
            Text(
              _reading(),
              style: small?.copyWith(
                color: Neon.text,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        LayoutBuilder(
          builder: (context, box) => GestureDetector(
            onTapDown: (d) => _touch(d.localPosition, box.maxWidth),
            onHorizontalDragUpdate: (d) =>
                _touch(d.localPosition, box.maxWidth),
            child: Semantics(
              image: true,
              label:
                  'Grafik FPS selama ${playedText(widget.playedMs)}, '
                  'terendah ${widget.lowest.round()}',
              child: CustomPaint(
                key: const Key('grafik'),
                size: Size(box.maxWidth, 150),
                painter: _ChartPainter(
                  widget.fps,
                  playedText(widget.playedMs),
                  _read,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Area {
  _Area(this.width, this.count);
  final double width;
  final int count;
  static const left = 32.0;

  double x(int index) =>
      count < 2 ? left : left + index / (count - 1) * (width - left - 4);

  int index(double x) => count < 2
      ? 0
      : ((x - left) / (width - left - 4) * (count - 1)).round().clamp(
          0,
          count - 1,
        );
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(this.fps, this.length, this.read);
  final List<double?> fps;
  final String length;
  final int? read;

  static const _top = 10.0;
  static const _bottom = 126.0;

  @override
  void paint(Canvas canvas, Size size) {
    final top = chartTop(fps);
    final area = _Area(size.width, fps.length);
    double y(double value) => _bottom - value / top * (_bottom - _top);
    final grid = Paint()..color = Neon.line;
    for (final value in [0.0, top / 2, top]) {
      canvas.drawLine(
        Offset(_Area.left, y(value)),
        Offset(size.width, y(value)),
        grid,
      );
      _text(canvas, decimal(value, 0), Offset(0, y(value) - 8));
    }
    _text(canvas, '0', const Offset(_Area.left, _bottom + 6));
    _text(canvas, length, Offset(size.width, _bottom + 6), end: true);

    final line = Paint()
      ..color = Neon.cyan
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final path = Path();
    for (var i = 0; i < fps.length; i++) {
      final value = fps[i];
      if (value == null) continue;
      final point = Offset(area.x(i), y(value));
      final joined = i > 0 && fps[i - 1] != null;
      joined
          ? path.lineTo(point.dx, point.dy)
          : path.moveTo(point.dx, point.dy);
      // Titik yang sendirian tidak membentuk garis.
      if (!joined && (i + 1 == fps.length || fps[i + 1] == null)) {
        canvas.drawCircle(point, 2, Paint()..color = Neon.cyan);
      }
    }
    canvas.drawPath(path, line);

    final index = read;
    if (index == null) return;
    final x = area.x(index);
    canvas.drawLine(
      Offset(x, _top),
      Offset(x, _bottom),
      Paint()..color = Neon.text,
    );
    final value = fps[index];
    if (value == null) return;
    canvas
      ..drawCircle(Offset(x, y(value)), 7, Paint()..color = Neon.ink)
      ..drawCircle(Offset(x, y(value)), 5, Paint()..color = Neon.cyan);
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
  bool shouldRepaint(_ChartPainter old) => old.fps != fps || old.read != read;
}
