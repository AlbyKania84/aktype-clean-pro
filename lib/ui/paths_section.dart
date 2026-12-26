import 'package:material_ui/material_ui.dart';

import '../data/cleaner_repository.dart';
import 'cleaner_view_model.dart';
import 'pairing_screen.dart';
import 'permission_tile.dart';
import 'theme.dart';
import 'widgets.dart';

String pathName(ShellPath path) => switch (path) {
  ShellPath.shizuku => 'Shizuku',
  ShellPath.adb => 'ADB bawaan',
  ShellPath.root => 'Root',
};

/// Memilih, menyiapkan, dan menguji jalur yang menghapus cache.
class PathsSection extends StatelessWidget {
  const PathsSection({required this.model, super.key});
  final CleanerViewModel model;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final status = model.permissions;
    if (status == null) return Text('Memeriksa…', style: text.bodyMedium);
    final showRoot = status.rootDetected || status.choice == PathChoice.root;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Jalur pembersih', style: text.titleMedium),
        const SizedBox(height: 4),
        Text(
          'Dipakai untuk menghapus cache semua aplikasi. Cukup satu yang siap; '
          'hasilnya sama di semua jalur.',
          style: text.bodyMedium,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final choice in PathChoice.values)
              if (choice != PathChoice.root || showRoot)
                ChoiceChip(
                  label: Text(_choiceName(choice)),
                  selected: status.choice == choice,
                  showCheckmark: false,
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  backgroundColor: Neon.surface,
                  selectedColor: Neon.cyan,
                  side: const BorderSide(color: Neon.line),
                  labelStyle: text.bodyMedium?.copyWith(
                    color: status.choice == choice ? Neon.ink : Neon.text,
                  ),
                  onSelected: (_) => model.setPathChoice(choice),
                ),
          ],
        ),
        if (status.choice == PathChoice.auto) ...[
          const SizedBox(height: 4),
          Text(
            'Otomatis memakai Shizuku bila aktif, lalu ADB bawaan, lalu root.',
            style: text.bodyMedium,
          ),
        ],
        const SizedBox(height: 14),
        NeonButton(
          label: model.pathBusy ? 'Tunggu sebentar…' : 'Uji sambungan',
          color: Neon.cyan,
          onPressed: model.pathBusy || !status.shellReady
              ? null
              : model.testConnection,
        ),
        const SizedBox(height: 8),
        Text(
          model.pathMessage ??
              (status.shellReady
                  ? 'Uji ini tidak menghapus apa pun.'
                  : 'Siapkan salah satu jalur di bawah dulu.'),
          style: text.bodyMedium?.copyWith(
            color: model.pathFailed ? Neon.orange : null,
          ),
        ),
        const SizedBox(height: 16),
        _shizuku(status),
        _adb(context, status),
        if (showRoot) _root(context, status),
      ],
    );
  }

  static String _choiceName(PathChoice choice) => switch (choice) {
    PathChoice.auto => 'Otomatis',
    PathChoice.shizuku => pathName(ShellPath.shizuku),
    PathChoice.adb => pathName(ShellPath.adb),
    PathChoice.root => pathName(ShellPath.root),
  };

  Widget _shizuku(PermissionStatus status) => PermissionTile(
    title: 'Shizuku',
    detail: switch (status) {
      PermissionStatus(shizukuGranted: true) => 'Siap dipakai.',
      PermissionStatus(shizukuInstalled: false) =>
        'Shizuku belum terpasang di HP ini.',
      PermissionStatus(shizukuRunning: false) =>
        'Shizuku belum berjalan. Buka aplikasinya, lalu tekan Mulai.',
      _ => 'Shizuku berjalan, tapi aplikasi ini belum diizinkan.',
    },
    granted: status.shizukuGranted,
    action: !status.shizukuInstalled
        ? null
        : (status.shizukuRunning ? 'Izinkan' : 'Buka Shizuku'),
    onPressed: status.shizukuRunning ? model.requestShizuku : model.openShizuku,
  );

  Widget _adb(BuildContext context, PermissionStatus status) {
    final auto = status.autoConnect;
    final usable =
        status.adbPaired &&
        status.wifiConnected &&
        (status.wirelessDebugging || auto);
    return PermissionTile(
      title: 'ADB bawaan',
      detail: switch (status) {
        PermissionStatus(adbPaired: false) =>
          'Tanpa aplikasi tambahan. Aplikasi ini tersambung ke ADB di HP ini '
              'sendiri lewat Debugging nirkabel. Sandingkan sekali saja.',
        PermissionStatus(wifiConnected: false) =>
          'Sudah tersanding, tapi Wi-Fi mati. Jalur ini membutuhkan Wi-Fi.',
        PermissionStatus(wirelessDebugging: true) => 'Siap dipakai.',
        _ when auto =>
          'Siap. Debugging nirkabel dinyalakan sebentar saat dibutuhkan.',
        _ =>
          'Sudah tersanding, tapi Debugging nirkabel mati. Nyalakan di Opsi '
              'pengembang.',
      },
      granted: usable,
      state: status.adbPaired && !usable ? 'Tersanding' : null,
      action: !status.adbPaired
          ? 'Sandingkan'
          : (status.wifiConnected ? 'Buka Debugging nirkabel' : null),
      onPressed: status.adbPaired
          ? model.openWirelessDebugging
          : () => _pair(context),
      footer: !status.adbPaired
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Sambung otomatis'),
                  subtitle: Text(
                    'Tetap siap setelah HP dinyalakan ulang.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  value: auto,
                  onChanged: model.pathBusy
                      ? null
                      : (on) => on
                            ? _confirmAuto(context)
                            : model.setAutoConnect(false),
                ),
                TextButton(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  onPressed: () => _pair(context),
                  child: const Text('Sandingkan ulang'),
                ),
              ],
            ),
    );
  }

  Widget _root(BuildContext context, PermissionStatus status) => PermissionTile(
    title: 'Root',
    detail: status.rootApproved
        ? 'Siap dipakai lewat su.'
        : (status.rootDetected
              ? 'Root terdeteksi. Hanya dipakai bila Anda mengizinkannya.'
              : 'Root tidak ditemukan di HP ini.'),
    granted: status.rootApproved,
    action: status.rootDetected ? 'Izinkan root' : null,
    onPressed: model.pathBusy ? null : () => model.setRootApproved(true),
    footer: !status.rootApproved
        ? null
        : TextButton(
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            onPressed: () => model.setRootApproved(false),
            child: const Text('Berhenti memakai root'),
          ),
  );

  void _pair(BuildContext context) => Navigator.of(
    context,
  ).push<void>(MaterialPageRoute(builder: (_) => PairingScreen(model: model)));

  Future<void> _confirmAuto(BuildContext context) async {
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Neon.surface,
        title: const Text('Nyalakan Sambung otomatis?'),
        content: const SingleChildScrollView(
          child: Text(
            'Aplikasi ini akan memberi dirinya sendiri izin Android '
            '"WRITE_SECURE_SETTINGS" lewat ADB. Izin itu bisa mengubah '
            'pengaturan sistem, tetapi di sini hanya dipakai untuk menyalakan '
            'Debugging nirkabel saat Anda memindai atau membersihkan, lalu '
            'mematikannya lagi.\n\n'
            'Wi-Fi tetap harus tersambung. Bila Android bertanya, centang '
            '"Selalu izinkan di jaringan ini". Izin itu hilang bila aplikasi '
            'dicopot.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Nyalakan'),
          ),
        ],
      ),
    );
    if (agreed ?? false) await model.setAutoConnect(true);
  }
}
