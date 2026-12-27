import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Membuka halaman info aplikasi supaya angkanya bisa dibandingkan.
const androidCheckLabel = 'Cek di Pengaturan Android';

class NeonButton extends StatelessWidget {
  const NeonButton({
    required this.label,
    required this.onPressed,
    this.color,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;

  /// Magenta bila tidak disebut.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? Neon.magenta;
    final enabled = onPressed != null;
    final shown = enabled ? color : Neon.line;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          if (enabled)
            BoxShadow(
              color: color.withValues(alpha: Neon.light ? 0.16 : 0.35),
              blurRadius: Neon.amoled ? 8 : 24,
            ),
        ],
      ),
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(58),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          backgroundColor: Neon.tint(shown, 0.12),
          foregroundColor: Neon.text,
          disabledForegroundColor: Neon.textSoft,
          side: BorderSide(color: shown, width: 1.6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontFamily: Neon.display,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        child: Text(label, textAlign: TextAlign.center),
      ),
    );
  }
}

/// Baris yang membuka layar lain: judul, keterangan, nilai, dan panah.
class LinkRow extends StatelessWidget {
  const LinkRow({
    required this.title,
    required this.detail,
    required this.value,
    required this.onTap,
    this.leading,
    super.key,
  });

  final String title;
  final String detail;
  final String value;
  final VoidCallback? onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: text.bodyLarge),
                  Text(detail, style: text.bodyMedium),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(value, style: text.titleMedium),
            Icon(Icons.chevron_right, color: Neon.textSoft),
          ],
        ),
      ),
    );
  }
}

class Notice extends StatelessWidget {
  const Notice({required this.text, this.action, this.onTap, super.key});

  final String text;
  final String? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    return Material(
      color: Neon.tint(Neon.orange, 0.10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: Neon.amoled ? BorderSide(color: Neon.orange) : BorderSide.none,
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Text(text, style: style?.copyWith(color: Neon.text)),
              ),
              if (action != null) ...[
                const SizedBox(width: 12),
                Text(
                  action!,
                  style: style?.copyWith(
                    color: Neon.orange,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Latar bilah navigasi tembus pandang, jadi isi daftar lewat di baliknya dan
/// ujungnya dinaikkan setinggi bilah itu.
extension AboveNavigation on EdgeInsets {
  EdgeInsets aboveNav(BuildContext context) =>
      copyWith(bottom: bottom + MediaQuery.paddingOf(context).bottom);
}

/// Logo Aktype Studio. Tulisannya putih, jadi di tema Terang diberi alas gelap.
class StudioLogo extends StatelessWidget {
  const StudioLogo({required this.width, super.key});
  final double width;

  @override
  Widget build(BuildContext context) {
    final logo = Image.asset(
      'assets/images/aktype_studio.png',
      width: width,
      semanticLabel: 'Aktype Studio',
    );
    if (!Neon.light) return logo;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Palette.dark.ink,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(padding: const EdgeInsets.all(12), child: logo),
    );
  }
}
