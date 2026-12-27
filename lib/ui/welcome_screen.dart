import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/cleaner_repository.dart';
import 'theme.dart';
import 'widgets.dart';

/// Menutup dengan nilai benar bila pengguna memilih Pindai dulu.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({required this.mode, super.key});
  final CleanMode mode;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final short = MediaQuery.sizeOf(context).height < 700;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(24, short ? 12 : 28, 24, 12),
                children: [
                  Center(child: _LockRing(size: short ? 88 : 132)),
                  const SizedBox(height: 24),
                  Text(
                    'Yang dihapus, dan yang tidak disentuh',
                    style: text.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 28),
                  Text('Tombol Bersihkan menghapus', style: text.titleMedium),
                  const SizedBox(height: 10),
                  const _Point(
                    icon: Icons.cleaning_services_outlined,
                    color: Neon.magenta,
                    title: 'Cache aplikasi',
                    detail:
                        'Data sementara. Aplikasi membuatnya lagi saat '
                        'dipakai, jadi pemakaian pertama bisa sedikit lebih '
                        'lambat.',
                  ),
                  if (mode == CleanMode.full)
                    const _Point(
                      icon: Icons.check_box_outlined,
                      color: Neon.magenta,
                      title: 'File sisa yang Anda centang',
                      detail:
                          'APK di folder Download memori internal, log lama, '
                          'folder kosong, dan folder aplikasi yang sudah '
                          'dicopot beserta seluruh isinya.',
                    ),
                  const SizedBox(height: 18),
                  Text(
                    'Tombol Bersihkan tidak menyentuh',
                    style: text.titleMedium,
                  ),
                  const SizedBox(height: 10),
                  for (final title in const [
                    'Foto, video, dan dokumen',
                    'Kartu SD, dan APK di luar folder Download',
                    'Chat dan media WhatsApp',
                    'Akun, login, dan data aplikasi',
                  ])
                    _Point(
                      icon: Icons.shield_outlined,
                      color: Neon.cyan,
                      title: title,
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Memindai tidak menghapus apa pun.',
                    style: text.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  NeonButton(
                    label: 'Pindai dulu',
                    color: Neon.cyan,
                    onPressed: () => Navigator.of(context).pop(true),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({
    required this.icon,
    required this.color,
    required this.title,
    this.detail,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.bodyLarge),
                if (detail != null) Text(detail!, style: text.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LockRing extends StatelessWidget {
  const _LockRing({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: const _RingPainter(),
        child: Icon(Icons.lock_outline, color: Neon.cyan, size: size / 3),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  const _RingPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 6;
    Paint stroke(double alpha, double width) => Paint()
      ..color = Neon.cyan.withValues(alpha: alpha)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = width;
    canvas
      ..drawCircle(center, radius, stroke(0.16, 9))
      ..drawCircle(center, radius, stroke(1, 2));
    for (var i = 0; i < 48; i++) {
      final angle = i / 48 * math.pi * 2;
      final direction = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(
        center + direction * (radius - 8),
        center + direction * (radius - (i % 4 == 0 ? 15 : 12)),
        stroke(i % 4 == 0 ? 0.8 : 0.4, 1.6),
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) => false;
}
