import 'package:material_ui/material_ui.dart';

import '../data/cleaner_repository.dart' show AppTheme, HoldEffect;
import 'appearance.dart';
import 'core/core_motion.dart';
import 'core/core_painter.dart';
import 'game/game_text.dart';
import 'shell/hold_core.dart';
import 'theme.dart';
import 'widgets.dart';

/// Tema dan efek tekan. Contohnya memakai pelukis dan waktu yang sama dengan
/// Beranda, tetapi layar ini tidak mengenal pembersihan sama sekali.
class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({required this.appearance, super.key});
  final Appearance appearance;

  static const _themes = [
    (AppTheme.dark, 'Gelap', 'Hitam kebiruan dengan cahaya neon.'),
    (AppTheme.amoled, 'AMOLED', 'Hitam murni, tanpa cahaya di latar.'),
    (AppTheme.light, 'Terang', 'Latar putih dengan warna yang lebih pekat.'),
    (AppTheme.phone, 'Ikuti HP', 'Berganti bersama mode gelap HP.'),
  ];

  static const _effects = [
    (
      HoldEffect.collapse,
      'Runtuh ke dalam',
      'Cincin mengecil, partikel tersedot, lalu meledak.',
    ),
    (
      HoldEffect.ring,
      'Cincin terisi',
      'Garis cincin menyala berputar sampai penuh.',
    ),
    (
      HoldEffect.waves,
      'Gelombang menutup',
      'Cincin datang dari luar dan mengunci satu per satu.',
    ),
    (
      HoldEffect.warp,
      'Lompat ruang',
      'Bintang memanjang jadi garis dan melesat makin cepat.',
    ),
  ];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: appearance,
    builder: (context, _) {
      final text = Theme.of(context).textTheme;
      return Scaffold(
        appBar: AppBar(title: const Text('Tampilan')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32).aboveNav(context),
          children: [
            if (appearance.unsaved) ...[
              const Notice(
                text:
                    'HP ini menolak menyimpan pilihannya, jadi hanya berlaku '
                    'sampai aplikasi ditutup.',
              ),
              const SizedBox(height: 16),
            ],
            Text('Tema', style: text.titleMedium),
            const SizedBox(height: 10),
            for (final (theme, name, detail) in _themes)
              _Choice(
                name: name,
                detail: detail,
                chosen: appearance.theme == theme,
                onTap: () => appearance.choose(theme: theme),
              ),
            if (appearance.theme == AppTheme.phone)
              GameSwitch(
                title: 'Pakai AMOLED saat gelap',
                detail: 'Hitam murni saat HP memakai mode gelap.',
                value: appearance.amoledAtNight,
                onChanged: (on) => appearance.choose(amoledAtNight: on),
              ),
            const SizedBox(height: 22),
            Text('Efek tekan', style: text.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Tampil selama lubang hitam di Beranda ditahan 2 detik.',
              style: text.bodyMedium,
            ),
            _Preview(effect: appearance.effect),
            Text(
              'Contoh, tidak membersihkan',
              style: text.bodyMedium,
              textAlign: TextAlign.center,
            ),
            if (MediaQuery.disableAnimationsOf(context)) ...[
              const SizedBox(height: 12),
              const Notice(
                text:
                    'Animasi Android sedang dimatikan, jadi semua efek hanya '
                    'tampil sebagai garis kemajuan.',
              ),
            ],
            const SizedBox(height: 16),
            for (final (effect, name, detail) in _effects)
              _Choice(
                name: name,
                detail: detail,
                chosen: appearance.effect == effect,
                onTap: () => appearance.choose(effect: effect),
              ),
          ],
        ),
      );
    },
  );
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.name,
    required this.detail,
    required this.chosen,
    required this.onTap,
  });
  final String name;
  final String detail;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: chosen,
        child: Material(
          color: Neon.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: chosen ? Neon.cyan : Neon.edge, width: 1.6),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, style: text.bodyLarge),
                        Text(detail, style: text.bodyMedium),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Icon(
                    chosen
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    color: chosen ? Neon.cyan : Neon.textSoft,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Preview extends StatefulWidget {
  const _Preview({required this.effect});
  final HoldEffect effect;

  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> with TickerProviderStateMixin {
  late final _motion = CoreMotion(this);

  static const _radius = 92.0;
  static const _height = 280.0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion.setReduced(MediaQuery.disableAnimationsOf(context));
  }

  @override
  void didUpdateWidget(_Preview old) {
    super.didUpdateWidget(old);
    if (old.effect != widget.effect) _motion.setPress(0);
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _motion.effect = widget.effect;
    final style = Theme.of(context).textTheme.bodyMedium;
    return ClipRect(
      child: SizedBox(
        height: _height,
        child: LayoutBuilder(
          builder: (context, box) => Stack(
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: CorePainter(
                      motion: _motion,
                      center: Offset(box.maxWidth / 2, _height / 2),
                      radius: _radius,
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: HoldCore(
                  // Efek lain mulai dari awal, bukan dari tengah tahanan.
                  key: ValueKey(widget.effect),
                  radius: _radius,
                  enabled: true,
                  blocked: () => null,
                  plain: _motion.plain,
                  label: 'Coba efek',
                  purpose: 'mencoba',
                  onProgress: _motion.setPress,
                  onHeld: _motion.explode,
                  builder: (context, hint, asked) => AnimatedBuilder(
                    animation: _motion.pressing,
                    builder: (_, label) => Transform.scale(
                      scale: _motion.labelScale,
                      child: label,
                    ),
                    child: SizedBox(
                      width: _radius * 1.35,
                      height: _radius * 1.2,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SizedBox(
                          width: _radius * 1.35,
                          child: Text(
                            hint,
                            textAlign: TextAlign.center,
                            style: style?.copyWith(
                              color: asked ? Neon.cyan : Neon.text,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
