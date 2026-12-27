import 'package:material_ui/material_ui.dart';

import 'cleaner_view_model.dart';
import 'paths_section.dart';
import 'permission_tile.dart';
import 'widgets.dart';

class PermissionsScreen extends StatelessWidget {
  const PermissionsScreen({required this.model, super.key});
  final CleanerViewModel model;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Izin')),
      body: ListenableBuilder(
        listenable: model,
        builder: (context, _) {
          final status = model.permissions;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32).aboveNav(context),
            children: [
              PathsSection(model: model),
              const SizedBox(height: 12),
              Text('Izin membaca', style: text.titleMedium),
              const SizedBox(height: 12),
              PermissionTile(
                title: 'Akses penggunaan',
                detail: 'Untuk membaca ukuran cache tiap aplikasi.',
                granted: status?.usageAccess ?? false,
                action: 'Buka pengaturan',
                onPressed: model.openUsageAccess,
              ),
              PermissionTile(
                title: 'Akses semua file',
                detail:
                    'Untuk mencari APK, log, dan file sementara. Foto, video, '
                    'dokumen, dan data WhatsApp tidak ikut dipindai.',
                granted: status?.allFiles ?? false,
                action: 'Buka pengaturan',
                onPressed: model.openAllFilesAccess,
              ),
              const SizedBox(height: 8),
              Text(
                'Izin internet hanya dipakai untuk tersambung ke ADB di HP ini '
                'sendiri. Tidak ada data yang dikirim ke luar.',
                style: text.bodyMedium,
              ),
            ],
          );
        },
      ),
    );
  }
}
