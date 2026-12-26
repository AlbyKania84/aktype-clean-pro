import 'package:material_ui/material_ui.dart';

import 'theme.dart';

class PermissionTile extends StatelessWidget {
  const PermissionTile({
    required this.title,
    required this.detail,
    required this.granted,
    this.state,
    this.action,
    this.onPressed,
    this.footer,
    super.key,
  });

  final String title;
  final String detail;
  final bool granted;

  /// Pengganti "Aktif" atau "Belum aktif".
  final String? state;
  final String? action;
  final VoidCallback? onPressed;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Neon.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: granted ? Neon.cyan.withValues(alpha: 0.6) : Neon.line,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: text.titleMedium)),
              const SizedBox(width: 12),
              Text(
                state ?? (granted ? 'Aktif' : 'Belum aktif'),
                style: text.bodyMedium?.copyWith(
                  color: granted ? Neon.cyan : Neon.orange,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(detail, style: text.bodyMedium),
          if (!granted && action != null) ...[
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 48),
                foregroundColor: Neon.text,
                side: const BorderSide(color: Neon.magenta),
              ),
              child: Text(action!),
            ),
          ],
          if (footer != null)
            Material(type: MaterialType.transparency, child: footer),
        ],
      ),
    );
  }
}
