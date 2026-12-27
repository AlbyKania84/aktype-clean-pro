import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../util/format.dart';
import '../theme.dart';
import '../widgets.dart';
import 'category_style.dart';
import 'delete_dialogs.dart';
import 'deletion_model.dart';
import 'deletion_painter.dart';

/// Menampilkan penghapusan yang sedang berjalan. Menutup layar ini tidak
/// menghentikannya.
class DeletionScreen extends StatefulWidget {
  const DeletionScreen({required this.model, required this.onSeen, super.key});
  final DeletionModel model;

  /// Hasilnya sudah tampil di sini, jadi tidak perlu ditampilkan lagi.
  final VoidCallback onSeen;

  @override
  State<DeletionScreen> createState() => _DeletionScreenState();
}

class _DeletionScreenState extends State<DeletionScreen>
    with SingleTickerProviderStateMixin {
  final _time = ValueNotifier<double>(0);
  final Map<DeletionRow, Rect> _areas = {};
  late final Ticker _clock = createTicker(_tick);
  Duration _last = Duration.zero;
  bool _seen = false;

  DeletionModel get _model => widget.model;

  @override
  void initState() {
    super.initState();
    _model.addListener(_changed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _model.still = MediaQuery.disableAnimationsOf(context);
    _runClock();
  }

  @override
  void dispose() {
    _model.removeListener(_changed);
    _clock.dispose();
    _time.dispose();
    super.dispose();
  }

  void _tick(Duration elapsed) {
    final seconds = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    _model.advance(seconds);
    _time.value += seconds;
  }

  void _runClock() {
    final run = !_model.still && !_model.settled;
    if (run == _clock.isActive) return;
    _last = Duration.zero;
    run ? _clock.start() : _clock.stop();
  }

  void _changed() {
    if (_model.broken) {
      final here = ModalRoute.of(context);
      if (here != null && here.isActive) {
        Navigator.of(context).removeRoute(here);
      }
      return;
    }
    if (_model.settled && !_seen) {
      _seen = true;
      widget.onSeen();
    }
    setState(_runClock);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(_model.settled ? 'Hasil penghapusan' : 'Menghapus file'),
    ),
    body: SafeArea(child: LayoutBuilder(builder: _layout)),
  );

  Widget _layout(BuildContext context, BoxConstraints limits) {
    final wide = limits.maxWidth > limits.maxHeight * 1.2;
    final ringSide = math.min(
      224.0,
      wide
          ? math.min(limits.maxWidth * 0.4, limits.maxHeight - 24)
          : limits.maxHeight * 0.4,
    );
    final ring = wide
        ? Rect.fromLTWH(
            20,
            (limits.maxHeight - ringSide) / 2,
            ringSide,
            ringSide,
          )
        : Rect.fromLTWH(
            (limits.maxWidth - ringSide) / 2,
            16,
            ringSide,
            ringSide,
          );
    final below = wide
        ? Rect.fromLTRB(ring.right + 24, 0, limits.maxWidth, limits.maxHeight)
        : Rect.fromLTRB(0, ring.bottom + 24, limits.maxWidth, limits.maxHeight);
    return Stack(
      children: [
        Positioned.fromRect(rect: ring, child: _ring()),
        Positioned.fromRect(
          rect: below,
          child: _model.settled ? _result(context) : _queue(context, below),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: DeletionParticles(
                  model: _model,
                  areaOf: (row) => _areas[row],
                  center: ring.center,
                  radius: ring.width / 2,
                  time: _time,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _ring() {
    final text = Theme.of(context).textTheme;
    final (value, label) = _middle();
    return RepaintBoundary(
      child: CustomPaint(
        painter: DeletionRing(
          fraction: _model.fraction,
          finished: _model.report != null,
          time: _time,
        ),
        child: Padding(
          padding: const EdgeInsets.all(38),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Semantics(
                container: true,
                liveRegion: _model.settled,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(value, style: text.headlineSmall),
                    const SizedBox(height: 4),
                    Text(
                      label,
                      textAlign: TextAlign.center,
                      style: text.bodyMedium,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  (String, String) _middle() {
    final report = _model.report;
    final plan = _model.plan;
    if (report == null || !_model.settled) {
      final verb = plan.trashCount == 0
          ? 'sudah dihapus'
          : plan.permanentCount == 0
          ? 'masuk sampah'
          : 'dihapus atau\nmasuk sampah';
      return (
        formatBytes(_model.doneBytes),
        '$verb\ndari ${formatBytes(_model.totalBytes)}',
      );
    }
    final freed = report.spaces.fold(0, (sum, s) => sum + s.after - s.before);
    if (report.deletedCount > 0 && freed > 0) {
      return ('+${formatBytes(freed)}', 'ruang kembali\nkosong');
    }
    if (report.deletedCount > 0) {
      return (formatBytes(report.deletedBytes), 'dihapus');
    }
    if (report.trashedCount > 0) {
      return (formatBytes(report.trashedBytes), 'masuk sampah');
    }
    return ('0 file', 'dihapus');
  }

  Widget _queue(BuildContext context, Rect area) {
    final text = Theme.of(context).textTheme;
    final scale = MediaQuery.textScalerOf(context);
    final height =
        20 +
        scale.scale(text.bodyLarge!.fontSize!) * 1.4 +
        scale.scale(text.bodyMedium!.fontSize!) * 1.5;
    final footer = 28 + scale.scale(text.bodyMedium!.fontSize!) * 3.2;
    final fit = math.max(1, ((area.height - footer) / height).floor());
    final rows = _model.rows;
    final visible = rows.take(fit).toList();
    final listed = visible.where((r) => r.state == RowState.waiting).length;
    final others = _model.waiting - listed;
    final tried = _model.doneCount + _model.failedCount;
    final slide = _model.still
        ? Duration.zero
        : const Duration(milliseconds: 320);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              for (final (index, row) in visible.indexed)
                AnimatedPositioned(
                  key: ValueKey(row.file.path),
                  duration: slide,
                  curve: Curves.easeInOut,
                  left: 20,
                  right: 20,
                  top: index * height,
                  height: height,
                  child: _row(row, () {
                    _areas[row] ??= Rect.fromLTWH(
                      area.left + 20,
                      area.top + index * height,
                      area.width - 40,
                      height,
                    );
                  }),
                ),
            ],
          ),
        ),
        SizedBox(
          height: footer,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (others > 0)
                  Text(
                    'dan ${countFiles(others)} lain',
                    style: text.bodyMedium,
                  ),
                Text(
                  'File ${groupDigits(math.min(tried + 1, _model.total))} '
                  'dari ${groupDigits(_model.total)}',
                  style: text.bodyMedium?.copyWith(color: Neon.text),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _row(DeletionRow row, VoidCallback onLeave) {
    final text = Theme.of(context).textTheme;
    final path = row.file.path;
    final failed = row.state == RowState.failed;
    final content = Row(
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: failed ? Neon.orange : row.file.kind.color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                path.substring(path.lastIndexOf('/') + 1),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.bodyLarge,
              ),
              if (failed)
                Text(
                  'Gagal: ${row.reason}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodyMedium?.copyWith(color: Neon.warning),
                ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Text(formatBytes(row.file.bytes), style: text.bodyMedium),
      ],
    );
    if (row.state != RowState.flying) return content;
    return AnimatedBuilder(
      animation: _time,
      child: content,
      builder: (context, child) {
        final age = _model.clock - row.start;
        if (age >= 0) onLeave();
        final k = (age / DeletionModel.fadeTime).clamp(0.0, 1.0);
        return Opacity(
          opacity: math.max(0, 1 - 2 * k),
          child: Transform.scale(scale: 1 - 0.12 * k, child: child),
        );
      },
    );
  }

  Widget _result(BuildContext context) {
    final report = _model.report!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            children: [
              Text(
                reportTitle(report),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              ...reportContent(context, report),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: NeonButton(
            label: 'Tutup',
            color: Neon.cyan,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
      ],
    );
  }
}
