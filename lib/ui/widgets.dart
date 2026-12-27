import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Membuka halaman info aplikasi supaya angkanya bisa dibandingkan.
const androidCheckLabel = 'Cek di Pengaturan Android';

class NeonButton extends StatelessWidget {
  const NeonButton({
    required this.label,
    required this.onPressed,
    this.color = Neon.magenta,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final shown = enabled ? color : Neon.line;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          if (enabled)
            BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 24),
        ],
      ),
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(58),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          backgroundColor: Color.alphaBlend(
            shown.withValues(alpha: 0.12),
            Neon.ink,
          ),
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
            const Icon(Icons.chevron_right, color: Neon.textSoft),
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
      color: Color.alphaBlend(Neon.orange.withValues(alpha: 0.10), Neon.ink),
      borderRadius: BorderRadius.circular(12),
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
