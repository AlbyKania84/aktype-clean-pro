import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../../util/format.dart';
import '../theme.dart';
import '../widgets.dart';
import 'app_text.dart';
import 'app_widgets.dart';

class AppDetailScreen extends StatelessWidget {
  const AppDetailScreen({
    required this.app,
    required this.listDate,
    required this.repository,
    super.key,
  });

  final ManagedApp app;
  final String listDate;
  final CleanerRepository repository;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final size = app.sizeBytes;
    final data = app.dataBytes;
    return Scaffold(
      appBar: AppBar(title: const Text('Rincian aplikasi')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32).aboveNav(context),
        children: [
          Row(
            children: [
              AppIcon(
                repository: repository,
                packageName: app.packageName,
                size: 56,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(app.label, style: text.titleLarge),
                    SelectableText(app.packageName, style: text.bodyMedium),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (app.locked case final reason? when app.installed) ...[
            Notice(text: 'Tidak bisa dihapus: $reason.'),
            const SizedBox(height: 16),
          ],
          if (showsRisk(app)) ...[
            RiskBadge(app.risk),
            const SizedBox(height: 4),
            Text(
              app.risk.meaning,
              style: text.bodyMedium?.copyWith(color: Neon.text),
            ),
            const SizedBox(height: 20),
          ],
          for (final (title, value) in [
            (
              'Asal',
              app.system
                  ? 'Bawaan HP${app.updated ? ', pernah diperbarui' : ''}'
                  : 'Dipasang sendiri',
            ),
            (
              'Keadaan',
              !app.installed
                  ? 'Sudah dihapus untuk pengguna ini'
                  : app.enabled
                  ? 'Terpasang'
                  : 'Terpasang, tetapi dinonaktifkan',
            ),
            if (size != null) ('Ukuran', formatBytes(size)),
            if (app.sizeUnread) ('Ukuran', 'Ukuran tidak terbaca'),
            if (data != null) ('Data dan cache', formatBytes(data)),
            if (app.neededBy.isNotEmpty)
              ('Dibutuhkan oleh', app.neededBy.join(', ')),
          ]) ...[
            Text(title, style: text.bodyMedium),
            Text(value, style: text.bodyLarge),
            const SizedBox(height: 14),
          ],
          if (app.description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('Penjelasan', style: text.titleMedium),
            const SizedBox(height: 6),
            SelectableText(
              app.description,
              style: text.bodyMedium?.copyWith(color: Neon.text),
            ),
            const SizedBox(height: 8),
            Text(
              'Teks asli berbahasa Inggris dari daftar Universal Android '
              'Debloater NG, ${listDateText(listDate)}.',
              style: text.bodyMedium,
            ),
          ],
          if (app.installed) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: () => repository.openAppInfo(app.packageName),
                child: const Text(androidCheckLabel),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
