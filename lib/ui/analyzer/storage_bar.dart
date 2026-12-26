import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../theme.dart';
import 'category_style.dart';

typedef Segment = ({String label, int bytes, Color color});

/// Semua bagian penyimpanan; jumlahnya sama dengan kapasitas.
List<Segment> storageSegments(StorageOverview overview) => [
  for (final total in overview.categories)
    (
      label: total.category.label,
      bytes: total.bytes,
      color: total.category.color,
    ),
  (label: restLabel(overview), bytes: overview.systemBytes, color: systemColor),
  (label: 'Kosong', bytes: overview.freeBytes, color: freeColor),
];

bool holdsApps(StorageOverview overview) =>
    overview.categories.any((total) => total.category == StorageCategory.apps);

/// Kartu SD tidak memuat sistem Android, jadi selisihnya disebut apa adanya.
String restLabel(StorageOverview overview) =>
    holdsApps(overview) ? 'Sistem dan lainnya' : 'Tidak terinci';

class StorageBar extends StatelessWidget {
  const StorageBar({required this.segments, this.height = 36, super.key});
  final List<Segment> segments;
  final double height;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(double.infinity, height),
    painter: _StackPainter(segments),
  );
}

class _StackPainter extends CustomPainter {
  const _StackPainter(this.segments);
  final List<Segment> segments;

  @override
  void paint(Canvas canvas, Size size) {
    final total = segments.fold(0, (sum, segment) => sum + segment.bytes);
    if (total == 0) return;
    final bar = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height * 0.28),
    );
    canvas
      ..drawRRect(
        bar.inflate(4),
        Paint()..color = Neon.magenta.withValues(alpha: 0.12),
      )
      ..save()
      ..clipRRect(bar)
      ..drawColor(Neon.ink, BlendMode.src);
    var from = 0.0;
    for (final segment in segments) {
      final width = size.width * segment.bytes / total;
      // Celah tipis memisahkan warna yang bersebelahan.
      final gap = width > 4 ? 1.5 : 0.0;
      canvas.drawRect(
        Rect.fromLTWH(from, 0, width - gap, size.height),
        Paint()..color = segment.color,
      );
      from += width;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StackPainter old) => old.segments != segments;
}
