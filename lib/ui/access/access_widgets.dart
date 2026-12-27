import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../apps/app_widgets.dart';
import '../theme.dart';

/// Angka utama dan satu penjelasan singkat di atas daftar.
class AccessHeadline extends StatelessWidget {
  const AccessHeadline({required this.title, required this.detail, super.key});
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: text.titleLarge),
          const SizedBox(height: 4),
          Text(detail, style: text.bodyMedium),
        ],
      ),
    );
  }
}

/// Ikon, nama, keterangan, dan satu kendali di kanan.
class AccessRow extends StatelessWidget {
  const AccessRow({
    required this.repository,
    required this.packageName,
    required this.label,
    required this.detail,
    this.trailing,
    this.onTap,
    super.key,
  });
  final CleanerRepository repository;
  final String packageName;
  final String label;
  final String detail;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Neon.line)),
        ),
        child: Row(
          children: [
            AppIcon(
              key: ValueKey(packageName),
              repository: repository,
              packageName: packageName,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: text.bodyLarge),
                  if (detail.isNotEmpty) Text(detail, style: text.bodyMedium),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ],
        ),
      ),
    );
  }
}

Future<bool> askFirst(
  BuildContext context, {
  required String title,
  required String detail,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(detail)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
