import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../apps/app_widgets.dart';
import '../theme.dart';
import '../widgets.dart';
import 'game_text.dart';

/// Memilih game, atau aplikasi yang tidak pernah ditutup. Langsung tersimpan.
class GamePickerScreen extends StatefulWidget {
  const GamePickerScreen({
    required this.repository,
    required this.title,
    required this.load,
    required this.save,
    super.key,
  });
  final CleanerRepository repository;
  final String title;
  final Future<List<GameApp>> Function() load;
  final Future<void> Function(String packageName, bool selected) save;

  @override
  State<GamePickerScreen> createState() => _GamePickerScreenState();
}

class _GamePickerScreenState extends State<GamePickerScreen> {
  final _search = TextEditingController();
  List<GameApp>? _apps;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final apps = await widget.load();
      if (mounted) setState(() => _apps = apps);
    } on CleanerException catch (e) {
      if (mounted) setState(() => _problem = e.message);
    }
  }

  Future<void> _toggle(GameApp app) async {
    final selected = !app.selected;
    try {
      await widget.save(app.packageName, selected);
      if (mounted) setState(() => app.selected = selected);
    } on CleanerException catch (e) {
      if (mounted) setState(() => _problem = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final words = _search.text.trim().toLowerCase();
    final found = [
      for (final app in _apps ?? const <GameApp>[])
        if (app.label.toLowerCase().contains(words) ||
            app.packageName.toLowerCase().contains(words))
          app,
    ];
    final games = found.where((a) => a.isGame).toList();
    final others = found.where((a) => !a.isGame).toList();
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: GameBody(
        behindBar: true,
        child: _apps == null && _problem == null
            ? const Center(child: CircularProgressIndicator())
            : CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                    sliver: SliverList.list(
                      children: [
                        if (_problem != null) ...[
                          Notice(text: _problem!),
                          const SizedBox(height: 12),
                        ],
                        TextField(
                          controller: _search,
                          textInputAction: TextInputAction.search,
                          decoration: const InputDecoration(
                            labelText: 'Cari nama atau paket',
                            prefixIcon: Icon(Icons.search),
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ],
                    ),
                  ),
                  ..._section('Game', games, titled: others.isNotEmpty),
                  ..._section(
                    'Aplikasi lain',
                    others,
                    titled: games.isNotEmpty,
                  ),
                  if (found.isEmpty && _apps != null)
                    const SliverPadding(
                      padding: EdgeInsets.all(20),
                      sliver: SliverToBoxAdapter(
                        child: Text('Tidak ditemukan'),
                      ),
                    ),
                  SliverPadding(
                    padding: const EdgeInsets.only(bottom: 20)
                        .aboveNav(context),
                  ),
                ],
              ),
      ),
    );
  }

  List<Widget> _section(
    String title,
    List<GameApp> apps, {
    required bool titled,
  }) => [
    if (apps.isNotEmpty && titled)
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
        sliver: SliverToBoxAdapter(
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
      ),
    SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      sliver: SliverList.builder(
        itemCount: apps.length,
        itemBuilder: (context, i) {
          final app = apps[i];
          return CheckboxListTile(
            key: ValueKey(app.packageName),
            value: app.selected,
            activeColor: Neon.cyan,
            onChanged: app.fixed ? null : (_) => _toggle(app),
            secondary: AppIcon(
              repository: widget.repository,
              packageName: app.packageName,
            ),
            title: Text(app.label),
            subtitle: app.fixed ? const Text('Selalu dijaga') : null,
          );
        },
      ),
    ),
  ];
}
