import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../../util/format.dart';
import '../bars.dart';
import '../widgets.dart';
import 'category_style.dart';

class AppsScreen extends StatefulWidget {
  const AppsScreen({required this.repository, super.key});
  final CleanerRepository repository;

  @override
  State<AppsScreen> createState() => _AppsScreenState();
}

class _AppsScreenState extends State<AppsScreen> {
  late final Future<List<AppUsage>> _apps = widget.repository.appUsage();
  String? _open;

  static int _total(AppUsage app) =>
      app.appBytes + app.dataBytes + app.cacheBytes;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(StorageCategory.apps.label)),
    body: FutureBuilder(
      future: _apps,
      builder: (context, snapshot) {
        final apps = snapshot.data ?? const <AppUsage>[];
        final largest = apps.isEmpty ? 0 : _total(apps.first);
        return ListView.builder(
          padding: const EdgeInsets.only(bottom: 32).aboveNav(context),
          itemCount: apps.length,
          itemBuilder: (context, index) => _app(apps[index], largest),
        );
      },
    ),
  );

  Widget _app(AppUsage app, int largest) {
    final open = _open == app.packageName;
    final color = StorageCategory.apps.color;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BreakdownRow(
          title: app.label,
          value: app.unread ? 'Ukuran tidak terbaca' : formatBytes(_total(app)),
          bar: NeonBar(
            value: _total(app),
            largest: largest,
            colors: [color, color],
          ),
          expanded: open,
          onTap: () => setState(() => _open = open ? null : app.packageName),
        ),
        if (open) ...[
          for (final (title, bytes) in [
            if (!app.unread) ...[
              ('Aplikasi', app.appBytes),
              ('Data', app.dataBytes),
              ('Cache', app.cacheBytes),
            ],
          ])
            BreakdownRow(
              title: title,
              value: formatBytes(bytes),
              bar: NeonBar(
                value: bytes,
                largest: _total(app),
                colors: [color, color],
              ),
              child: true,
            ),
          Padding(
            padding: const EdgeInsets.only(left: 28),
            child: TextButton(
              onPressed: () => widget.repository.openAppInfo(app.packageName),
              child: const Text(androidCheckLabel),
            ),
          ),
        ],
      ],
    );
  }
}
