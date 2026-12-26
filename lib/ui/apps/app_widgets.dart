import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../../util/format.dart';
import '../theme.dart';
import 'app_text.dart';

class RiskBadge extends StatelessWidget {
  const RiskBadge(this.risk, {super.key});
  final AppRisk risk;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ExcludeSemantics(child: Icon(risk.icon, size: 18, color: risk.color)),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          risk.label,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: risk.color, fontWeight: FontWeight.w700),
        ),
      ),
    ],
  );
}

/// Ikon asli aplikasi, dimuat saat barisnya terlihat.
class AppIcon extends StatefulWidget {
  const AppIcon({
    required this.repository,
    required this.packageName,
    this.size = 40,
    super.key,
  });

  final CleanerRepository repository;
  final String packageName;
  final double size;

  @override
  State<AppIcon> createState() => _AppIconState();
}

class _AppIconState extends State<AppIcon> {
  late final Future<Uint8List?> _image = widget.repository
      .appIcon(widget.packageName)
      .catchError((Object _) => null);

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: widget.size,
      child: FutureBuilder(
        future: _image,
        builder: (context, found) => found.data == null
            ? Icon(Icons.android, color: Neon.line, size: widget.size * 0.8)
            : Image.memory(found.data!, gaplessPlayback: true),
      ),
    ),
  );
}

class AppRow extends StatelessWidget {
  const AppRow({
    required this.app,
    required this.repository,
    required this.chosen,
    required this.onToggle,
    required this.onOpen,
    super.key,
  });

  final ManagedApp app;
  final CleanerRepository repository;
  final bool chosen;

  /// Null bila tidak bisa dipilih.
  final VoidCallback? onToggle;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final size = app.sizeBytes;
    return Row(
      children: [
        SizedBox(
          width: 48,
          height: 48,
          child: app.locked != null && app.installed
              ? const Tooltip(
                  message: 'Tidak bisa dihapus',
                  child: Icon(Icons.lock_outline, color: Neon.textSoft),
                )
              : Checkbox(
                  value: chosen,
                  semanticLabel: 'Pilih ${app.label}',
                  onChanged: onToggle == null ? null : (_) => onToggle!(),
                ),
        ),
        Expanded(
          child: InkWell(
            onTap: onOpen,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  AppIcon(
                    key: ValueKey(app.packageName),
                    repository: repository,
                    packageName: app.packageName,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(app.label, style: text.bodyLarge),
                        Text(app.packageName, style: text.bodyMedium),
                        if (showsRisk(app)) RiskBadge(app.risk),
                        if (app.sizeUnread)
                          Text('Ukuran tidak terbaca', style: text.bodyMedium),
                      ],
                    ),
                  ),
                  if (size != null) ...[
                    const SizedBox(width: 8),
                    Text(formatBytes(size), style: text.bodyLarge),
                  ],
                  const Icon(Icons.chevron_right, color: Neon.textSoft),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
