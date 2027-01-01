import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../apps/app_text.dart';
import '../apps/app_widgets.dart';
import '../device/tab_strip.dart';
import '../theme.dart';
import '../widgets.dart';
import 'ready_commands.dart';

TextStyle monospace(double size, {Color? color, FontWeight? weight}) =>
    TextStyle(
      fontFamily: 'monospace',
      fontFamilyFallback: const ['Manrope'],
      fontSize: size,
      height: 1.4,
      color: color ?? Neon.text,
      fontWeight: weight ?? FontWeight.w400,
    );

Future<T?> _sheet<T>(
  BuildContext context,
  Widget child, {
  bool closable = true,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  isDismissible: closable,
  enableDrag: closable,
  builder: (context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: child,
  ),
);

/// Isi lembar yang tingginya mengikuti isinya.
class _Plain extends StatelessWidget {
  const _Plain({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    ),
  );
}

class _CommandBox extends StatelessWidget {
  const _CommandBox(this.command);
  final String command;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(maxHeight: 220),
    decoration: BoxDecoration(
      color: Neon.surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Neon.edge),
    ),
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Text(command, style: monospace(13)),
    ),
  );
}

class _TwoButtons extends StatelessWidget {
  const _TwoButtons({required this.action, required this.color});
  final String action;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 12,
    children: [
      Expanded(
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            foregroundColor: Neon.text,
            side: BorderSide(color: Neon.edge),
          ),
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Batal'),
        ),
      ),
      Expanded(
        child: FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            backgroundColor: color,
            foregroundColor: Neon.ink,
          ),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(action),
        ),
      ),
    ],
  );
}

Widget _point(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.only(bottom: 8),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('•  ', style: Theme.of(context).textTheme.bodyMedium),
      Expanded(
        child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
      ),
    ],
  ),
);

/// Benar bila disetujui. Selalu ditanya ulang, tidak ada pilihan "jangan tanya".
Future<bool> confirmCommand(
  BuildContext context,
  TerminalCheck check, {
  required bool root,
}) async =>
    await _sheet<bool>(
      context,
      Builder(
        builder: (context) => _Plain(
          title: 'Jalankan perintah ini?',
          children: [
            _CommandBox(check.command),
            const SizedBox(height: 12),
            if (check.danger case final danger?) ...[
              Notice(text: 'Bahaya. $danger'),
              const SizedBox(height: 12),
            ],
            for (final risk in check.risks) _point(context, '$risk.'),
            if (root)
              _point(
                context,
                'Berjalan sebagai root, jadi Android tidak membatasinya.',
              ),
            const SizedBox(height: 8),
            _TwoButtons(action: 'Jalankan', color: Neon.orange),
          ],
        ),
      ),
    ) ??
    false;

/// Tempelan banyak baris dilihat dulu, lalu hanya dimasukkan ke kolom ketik.
Future<bool> confirmPaste(BuildContext context, String text) async =>
    await _sheet<bool>(
      context,
      Builder(
        builder: (context) => _Plain(
          title: 'Tempelan berisi ${text.trim().split('\n').length} baris',
          children: [
            _CommandBox(text.trim()),
            const SizedBox(height: 12),
            Text(
              'Baca dulu semuanya. Belum ada yang dijalankan sampai Anda '
              'menekan Jalankan.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            _TwoButtons(action: 'Masukkan', color: Neon.cyan),
          ],
        ),
      ),
    ) ??
    false;

/// Null bila ditutup tanpa menyetujui; selain itu apakah terminalnya dikunci.
Future<bool?> showTerminalNotice(
  BuildContext context, {
  required bool offerLock,
}) {
  var lock = false;
  return _sheet<bool>(
    context,
    closable: false,
    StatefulBuilder(
      builder: (context, change) => _Plain(
        title: 'Sebelum memakai Terminal',
        children: [
          for (final text in const [
            'Perintah benar-benar dijalankan di HP ini. Yang salah bisa '
                'menghapus data atau merusak aplikasi.',
            'Jangan menempel perintah dari orang yang tidak Anda percaya.',
            'Perintah yang dikenali berisiko ditanyakan dulu, tetapi '
                'pemeriksaannya tidak menangkap semuanya.',
            'Ketikan dan hasilnya tidak dikirim ke mana pun. 100 perintah '
                'terakhir disimpan di HP ini, jadi jangan mengetik kata sandi.',
            'Folder dari cd dan variabel bertahan ke perintah berikutnya; alias '
                'dan fungsi tidak. Program layar penuh seperti vi tidak '
                'didukung.',
          ])
            _point(context, text),
          if (offerLock)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: lock,
              onChanged: (on) => change(() => lock = on ?? false),
              title: Text(
                'Lindungi Terminal dengan pola kunci aplikasi',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          const SizedBox(height: 8),
          NeonButton(
            label: 'Saya mengerti',
            color: Neon.cyan,
            onPressed: () => Navigator.of(context).pop(lock),
          ),
        ],
      ),
    ),
  );
}

Future<void> chooseTextSize(
  BuildContext context,
  int size,
  ValueChanged<int> onChanged,
) => _sheet<void>(
  context,
  StatefulBuilder(
    builder: (context, change) => _Plain(
      title: 'Ukuran huruf',
      children: [
        Text('\$ getprop ro.product.model', style: monospace(size.toDouble())),
        Slider(
          value: size.toDouble(),
          min: 10,
          max: 22,
          divisions: 12,
          label: '$size',
          onChanged: (value) {
            change(() => size = value.round());
            onChanged(size);
          },
        ),
      ],
    ),
  ),
);

/// Lembar tinggi berisi judul dan daftar.
class _Tall extends StatelessWidget {
  const _Tall({required this.title, this.action, required this.child});
  final String title;
  final Widget? action;
  final Widget child;

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    heightFactor: 0.86,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              ?action,
            ],
          ),
        ),
        Expanded(child: child),
      ],
    ),
  );
}

/// Mengembalikan perintah yang diketuk. Tidak pernah menjalankannya.
Future<String?> pickHistory(
  BuildContext context,
  List<String> history, {
  required VoidCallback onClear,
}) => _sheet<String>(
  context,
  Builder(
    builder: (context) => _Tall(
      title: 'Riwayat',
      action: history.isEmpty
          ? null
          : TextButton(
              onPressed: () {
                onClear();
                Navigator.of(context).pop();
              },
              child: const Text('Hapus semua'),
            ),
      child: history.isEmpty
          ? Center(
              child: Text(
                'Belum ada perintah',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(
                20,
                4,
                20,
                16,
              ).aboveNav(context),
              itemCount: history.length,
              itemBuilder: (context, index) {
                final command = history[history.length - 1 - index];
                return InkWell(
                  onTap: () => Navigator.of(context).pop(command),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: Neon.line)),
                    ),
                    child: Text(
                      command,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: monospace(13),
                    ),
                  ),
                );
              },
            ),
    ),
  ),
);

/// Laci Siap pakai. Mengembalikan teks untuk kolom ketik, tidak menjalankannya.
Future<String?> pickReady(BuildContext context, CleanerRepository repository) =>
    _sheet<String>(context, ReadyDrawer(repository: repository));

class ReadyDrawer extends StatefulWidget {
  const ReadyDrawer({required this.repository, super.key});
  final CleanerRepository repository;

  @override
  State<ReadyDrawer> createState() => _ReadyDrawerState();
}

class _ReadyDrawerState extends State<ReadyDrawer> {
  List<String> _animation = const ['1', '1', '1'];
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final found = await widget.repository.terminalAnimation();
      if (mounted && found.length == 3) setState(() => _animation = found);
    } on CleanerException {
      // Nilai bawaan Android tetap dipakai.
    }
  }

  Future<void> _choose(ReadyRow row, ReadyCommand ready) async {
    final apps = ready.apps;
    if (apps == null) return Navigator.of(context).pop(ready.command);
    final chosen = await _sheet<ManagedApp>(
      context,
      AppPicker(
        repository: widget.repository,
        title: ready.label ?? row.name,
        apps: apps,
      ),
    );
    if (chosen != null && mounted) {
      Navigator.of(context).pop(ready.fill(chosen.packageName));
    }
  }

  @override
  Widget build(BuildContext context) {
    final groups = readyCommands(_animation);
    final rows = groups.values.elementAt(_tab);
    return _Tall(
      title: 'Perintah siap pakai',
      child: Column(
        children: [
          TabStrip(
            labels: [...groups.keys],
            selected: _tab,
            onSelect: (tab) => setState(() => _tab = tab),
          ),
          Expanded(
            child: ListView(
              key: ValueKey(_tab),
              padding: const EdgeInsets.fromLTRB(
                20,
                8,
                20,
                16,
              ).aboveNav(context),
              children: [
                Text(
                  'Ketukan hanya mengisi kolom ketik. Belum ada yang '
                  'dijalankan.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                for (final row in rows) _row(context, row),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, ReadyRow row) {
    final text = Theme.of(context).textTheme;
    final reverse = row.reverse;
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Neon.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () => _choose(row, row.main),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(row.name, style: text.bodyLarge),
                    Text(row.detail, style: text.bodyMedium),
                    const SizedBox(height: 4),
                    Text(
                      row.main.command.replaceAll('PKG', 'nama.paket'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: monospace(12, color: Neon.cyan),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (reverse != null) ...[
            const SizedBox(width: 10),
            SizedBox(
              width: 104,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                  foregroundColor: Neon.text,
                  side: BorderSide(color: Neon.edge),
                ),
                onPressed: () => _choose(row, reverse),
                child: Text(reverse.label!, textAlign: TextAlign.center),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class AppPicker extends StatefulWidget {
  const AppPicker({
    required this.repository,
    required this.title,
    required this.apps,
    super.key,
  });
  final CleanerRepository repository;
  final String title;
  final AppsFor apps;

  @override
  State<AppPicker> createState() => _AppPickerState();
}

class _AppPickerState extends State<AppPicker> {
  final _search = TextEditingController();
  List<ManagedApp>? _found;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
    unawaited(_load());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final found = await widget.repository.managedApps();
      if (!mounted) return;
      setState(() => _found = found.apps.where(widget.apps.offers).toList());
    } on CleanerException catch (e) {
      if (mounted) setState(() => _problem = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final query = _search.text.trim().toLowerCase();
    final shown = [
      for (final app in _found ?? const <ManagedApp>[])
        if (app.label.toLowerCase().contains(query) ||
            app.packageName.toLowerCase().contains(query))
          app,
    ];
    return _Tall(
      title: 'Pilih aplikasi',
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${widget.title}. ${widget.apps.detail}',
                  style: text.bodyMedium,
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _search,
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
          Expanded(
            child: _problem != null
                ? Padding(
                    padding: const EdgeInsets.all(20),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Notice(text: _problem!),
                    ),
                  )
                : _found == null
                ? const Center(
                    child: CircularProgressIndicator(semanticsLabel: 'Memuat'),
                  )
                : shown.isEmpty
                ? Center(
                    child: Text(
                      query.isEmpty ? 'Tidak ada aplikasi' : 'Tidak ditemukan',
                      style: text.bodyMedium,
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(
                      20,
                      0,
                      20,
                      16,
                    ).aboveNav(context),
                    itemCount: shown.length,
                    itemBuilder: (context, index) => _row(text, shown[index]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _row(TextTheme text, ManagedApp app) => InkWell(
    key: ValueKey(app.packageName),
    onTap: () => Navigator.of(context).pop(app),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          AppIcon(repository: widget.repository, packageName: app.packageName),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(app.label, style: text.bodyLarge),
                Text(app.packageName, style: text.bodyMedium),
                if (showsRisk(app)) RiskBadge(app.risk),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
