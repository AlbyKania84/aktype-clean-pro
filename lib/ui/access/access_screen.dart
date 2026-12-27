import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../device/device_text.dart';
import '../device/tab_strip.dart';
import '../theme.dart';
import '../widgets.dart';
import 'access_widgets.dart';
import 'lock_tab.dart';
import 'problem_notice.dart';

/// Autostart, jaringan, dan menyembunyikan aplikasi. Yang tampil adalah jawaban Android.
class AccessScreen extends StatefulWidget {
  const AccessScreen({required this.repository, this.search = '', super.key});
  final CleanerRepository repository;
  final String search;

  @override
  State<AccessScreen> createState() => _AccessScreenState();
}

class _AccessScreenState extends State<AccessScreen> {
  late final _search = TextEditingController(text: widget.search);
  AccessOverview? _found;
  String? _problem;
  late bool _system = widget.search.isNotEmpty;
  bool _working = false;

  CleanerRepository get _repository => widget.repository;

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

  Future<void> _load({bool byUser = false}) async {
    if (byUser) setState(() => _working = true);
    String? problem;
    AccessOverview? found;
    try {
      found = await _repository.appAccess(startedByUser: byUser);
      // Tanpa ketukan, jalur yang belum tersambung bukan kesalahan.
      if (byUser) problem = found.problem;
    } on CleanerException catch (e) {
      problem = e.message;
    }
    if (!mounted) return;
    setState(() {
      _found = found ?? _found;
      _problem = problem;
      _working = false;
    });
    if (found != null && found.reapplied > 0) {
      _say('${found.reapplied} pilihan jaringan dipasang lagi');
    }
  }

  /// Hasilnya dibaca ulang, berhasil ataupun tidak.
  Future<void> _change(Future<String?> Function() act, {String? done}) async {
    if (_working) return;
    setState(() => _working = true);
    String? problem;
    try {
      problem = await act();
    } on CleanerException catch (e) {
      problem = e.message;
    }
    await _load();
    if (!mounted) return;
    setState(() {
      _problem = problem;
      _working = false;
    });
    if (problem == null && done != null) _say(done);
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  bool get _asleep => _found!.asleep;
  bool get _maker => _found!.startKind == StartKind.maker;

  List<AppAccess> get _shown {
    final query = _search.text.trim().toLowerCase();
    return [
      for (final app in _found!.apps)
        if ((_system || !app.system || app.launchable) &&
            (app.label.toLowerCase().contains(query) ||
                app.packageName.toLowerCase().contains(query)))
          app,
    ];
  }

  Future<void> _start(AppAccess app) async {
    final allow = !app.startAllowed!;
    if (!allow && app.warning != null) {
      final sure = await askFirst(
        context,
        title: _maker
            ? 'Matikan autostart ${app.label}?'
            : 'Batasi ${app.label}?',
        detail: '${app.warning}.',
        action: _maker ? 'Matikan' : 'Batasi',
      );
      if (!sure) return;
    }
    await _change(() => _repository.setAppStart(app.packageName, allow));
  }

  Future<void> _network(AppAccess app) async {
    if (_asleep) return _load(byUser: true);
    final mode = await showModalBottomSheet<NetworkMode>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Jaringan ${app.label}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (app.warning != null) ...[
                const SizedBox(height: 8),
                Text('Bila dibatasi: ${app.warning!.toLowerCase()}.'),
              ],
              const SizedBox(height: 8),
              for (final mode in NetworkMode.values)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  selected: mode == app.network,
                  selectedColor: Neon.cyan,
                  title: Text(_modeName(mode)),
                  subtitle: Text(switch (mode) {
                    NetworkMode.free => 'Tidak dibatasi',
                    NetworkMode.wifiOnly =>
                      'Data seluler dan Wi-Fi berbayar ditutup',
                    NetworkMode.blocked => 'Semua jaringan ditutup',
                  }),
                  trailing: mode == app.network
                      ? const Icon(Icons.check)
                      : null,
                  onTap: () => Navigator.of(context).pop(mode),
                ),
            ],
          ),
        ),
      ),
    );
    if (mode == null || !mounted) return;
    await _change(() => _repository.setAppNetwork(app.packageName, mode));
  }

  Future<void> _hide(AppAccess app) async {
    final sure = await askFirst(
      context,
      title: 'Sembunyikan ${app.label}?',
      detail:
          'Tanpa root, ikonnya saja tidak bisa disembunyikan. Jadi aplikasinya '
          'dinonaktifkan: berhenti total dan tidak menerima notifikasi. '
          'Datanya tetap ada.\n\n'
          '${app.warning == null ? '' : '${app.warning}.\n\n'}'
          'Tampilkan lagi semuanya sebelum Aktype Clean Pro dicopot, karena '
          'aplikasi yang tersembunyi akan tetap nonaktif.',
      action: 'Sembunyikan',
    );
    if (!sure) return;
    await _change(
      () => _repository.setAppHidden(app.packageName, true),
      done: '${app.label} disembunyikan',
    );
  }

  Future<void> _startPage() async {
    final opened = await _repository.openStartPage();
    if (!opened && mounted) {
      _say('Halaman autostart HP ini tidak ditemukan');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Izin aplikasi'),
      bottom: _working
          ? const PreferredSize(
              preferredSize: Size.fromHeight(3),
              child: LinearProgressIndicator(
                minHeight: 3,
                semanticsLabel: 'Sedang bekerja',
              ),
            )
          : null,
    ),
    body: _found == null
        ? _problem == null
              ? const Center(
                  child: CircularProgressIndicator(semanticsLabel: 'Memuat'),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Notice(text: _problem!, action: 'Coba lagi', onTap: _load),
                  ],
                )
        : AbsorbPointer(
            absorbing: _working,
            child: SwipeTabs(
              labels: [
                if (_maker) 'Autostart' else 'Latar belakang',
                'Jaringan',
                'Sembunyikan',
                'Kunci',
              ],
              scrolls: true,
              onSelect: (_) => setState(() => _problem = null),
              page: (context, tab) =>
                  tab == 3 ? LockTab(repository: _repository) : _page(tab),
            ),
          ),
  );

  Widget _page(int tab) {
    final rows = switch (tab) {
      0 => _starts(),
      1 => _networks(),
      _ => _hidden(),
    };
    return ListView.builder(
      key: PageStorageKey(tab),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 28).aboveNav(context),
      itemCount: rows.length,
      itemBuilder: (context, index) => rows[index],
    );
  }

  List<Widget> _head(String title, String detail) => [
    AccessHeadline(title: title, detail: detail),
    if (_asleep)
      _gap(
        Notice(
          text: 'Keadaannya belum dibaca karena jalurnya belum tersambung.',
          action: 'Baca sekarang',
          onTap: () => _load(byUser: true),
        ),
      ),
    if (_problem case final problem?) _gap(ProblemNotice(problem)),
  ];

  List<Widget> _tools() => [
    TextField(
      controller: _search,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        labelText: 'Cari nama atau paket',
        prefixIcon: const Icon(Icons.search),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Kosongkan pencarian',
                onPressed: _search.clear,
                icon: const Icon(Icons.close),
              ),
        isDense: true,
        border: const OutlineInputBorder(),
      ),
    ),
    SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      title: const Text('Tampilkan bagian sistem'),
      value: _system,
      onChanged: (on) => setState(() => _system = on),
    ),
    if (_shown.isEmpty) const Text('Tidak ada aplikasi yang cocok.'),
  ];

  static Widget _gap(Widget child) =>
      Padding(padding: const EdgeInsets.only(bottom: 12), child: child);

  Widget _lock(String reason) => Tooltip(
    message: reason,
    triggerMode: TooltipTriggerMode.tap,
    child: const Padding(
      padding: EdgeInsets.all(12),
      child: Icon(Icons.lock_outline, color: Neon.textSoft),
    ),
  );

  List<Widget> _starts() {
    final apps = _found!.apps.where((app) => app.startAllowed != null);
    final count = apps
        .where((app) => app.startLocked == null && app.startAllowed == _maker)
        .length;
    return [
      ..._head(
        _asleep
            ? (_maker ? 'Autostart' : 'Batasi latar belakang')
            : _maker
            ? '$count aplikasi boleh autostart'
            : '$count aplikasi dibatasi di latar belakang',
        _maker
            ? 'Yang dimatikan tidak menyala sendiri setelah HP dinyalakan '
                  'atau saat ada pesan masuk.'
            : 'HP ini tidak membuka sakelar autostart. Yang tersedia adalah '
                  'pembatasan latar belakang milik Android.',
      ),
      _gap(
        OutlinedButton.icon(
          onPressed: _startPage,
          icon: const Icon(Icons.open_in_new, size: 18),
          label: const Text('Buka halaman autostart HP'),
        ),
      ),
      ..._tools(),
      for (final app in _shown)
        AccessRow(
          repository: _repository,
          packageName: app.packageName,
          label: app.label,
          detail:
              app.startLocked ??
              (_asleep
                  ? ''
                  : app.startAllowed == null
                  ? refused
                  : app.warning ?? ''),
          onTap: _asleep ? () => _load(byUser: true) : null,
          trailing: app.startLocked != null
              ? _lock(app.startLocked!)
              : app.startAllowed == null
              ? null
              : MergeSemantics(
                  child: Semantics(
                    label:
                        '${_maker ? 'Autostart' : 'Batasi latar belakang'} '
                        '${app.label}',
                    child: Switch(
                      value: app.startAllowed == _maker,
                      onChanged: (_) => _start(app),
                    ),
                  ),
                ),
        ),
    ];
  }

  static String _modeName(NetworkMode mode) => switch (mode) {
    NetworkMode.free => 'Bebas',
    NetworkMode.wifiOnly => 'Wi-Fi saja',
    NetworkMode.blocked => 'Diblokir',
  };

  List<Widget> _networks() {
    final found = _found!;
    if (found.networkProblem case final problem?) {
      return _head('Tidak tersedia', '$problem.');
    }
    // Hanya pilihan dari sini yang terbukti berlaku. Pembatasan dari Setelan HP
    // memakai daftar yang sama, jadi diberi keterangan sendiri.
    final count = found.apps
        .where(
          (app) =>
              app.wantedNetwork != null && app.wantedNetwork == app.network,
        )
        .length;
    return [
      ..._head(
        _asleep ? 'Jaringan per aplikasi' : '$count aplikasi dibatasi',
        'Android menghapus aturan ini setiap HP dinyalakan ulang. Pilihan '
        'Anda disimpan supaya bisa dipasang lagi.',
      ),
      if (found.lostNetwork > 0)
        _gap(
          Notice(
            text:
                '${found.lostNetwork} pilihan jaringan sedang tidak berlaku, '
                'biasanya karena HP baru dinyalakan ulang.',
            action: 'Pasang lagi',
            onTap: () => _change(
              _repository.reapplyNetwork,
              done: 'Pilihan jaringan dipasang lagi',
            ),
          ),
        ),
      ..._tools(),
      for (final app in _shown)
        AccessRow(
          repository: _repository,
          packageName: app.packageName,
          label: app.label,
          detail:
              app.networkLocked ??
              (app.wantedNetwork != null && app.wantedNetwork != app.network
                  ? 'Pilihan Anda: ${_modeName(app.wantedNetwork!)}, '
                        'sedang tidak berlaku'
                  : app.wantedNetwork == null &&
                        (app.network ?? NetworkMode.free) != NetworkMode.free
                  ? 'Dibatasi dari luar aplikasi ini'
                  : ''),
          onTap: app.networkLocked == null ? () => _network(app) : null,
          trailing: app.networkLocked != null
              ? _lock(app.networkLocked!)
              : app.network == null
              ? null
              : Text(
                  _modeName(app.network!),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: app.network == NetworkMode.free
                        ? Neon.textSoft
                        : Neon.orange,
                  ),
                ),
        ),
    ];
  }

  Widget _section(String title) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium),
  );

  List<Widget> _hidden() {
    final here = _found!.apps.where((app) => app.hiddenHere).toList();
    final elsewhere = _shown
        .where((app) => !app.enabled && !app.hiddenHere)
        .toList();
    return [
      AccessHeadline(
        title: '${here.length} aplikasi disembunyikan',
        detail:
            'Aplikasi yang disembunyikan berhenti total dan tidak menerima '
            'notifikasi. Datanya tetap ada.',
      ),
      if (_problem case final problem?) _gap(ProblemNotice(problem)),
      for (final app in here)
        AccessRow(
          repository: _repository,
          packageName: app.packageName,
          label: app.label,
          detail: 'Ketuk untuk menampilkan dan membukanya',
          onTap: () =>
              _change(() => _repository.openHiddenApp(app.packageName)),
          trailing: IconButton(
            tooltip: 'Tampilkan lagi ${app.label}',
            onPressed: () => _change(
              () => _repository.setAppHidden(app.packageName, false),
              done: '${app.label} ditampilkan lagi',
            ),
            icon: const Icon(Icons.visibility_outlined, color: Neon.cyan),
          ),
        ),
      if (here.isNotEmpty) ...[
        const SizedBox(height: 12),
        NeonButton(
          label: 'Tampilkan semua lagi',
          color: Neon.cyan,
          onPressed: () => _change(
            _repository.showAllHidden,
            done: 'Semua ditampilkan lagi',
          ),
        ),
        const SizedBox(height: 16),
      ],
      ..._tools(),
      for (final app in _shown.where((app) => app.enabled))
        AccessRow(
          repository: _repository,
          packageName: app.packageName,
          label: app.label,
          detail: app.hideLocked ?? '',
          trailing: app.hideLocked != null
              ? _lock(app.hideLocked!)
              : IconButton(
                  tooltip: 'Sembunyikan ${app.label}',
                  onPressed: () => _hide(app),
                  icon: const Icon(Icons.visibility_off_outlined),
                ),
        ),
      if (elsewhere.isNotEmpty) ...[
        _section('Dinonaktifkan di tempat lain'),
        for (final app in elsewhere)
          AccessRow(
            repository: _repository,
            packageName: app.packageName,
            label: app.label,
            detail: 'Atur lewat halaman info aplikasinya',
            trailing: const Icon(Icons.chevron_right, color: Neon.textSoft),
            onTap: () => _repository.openAppInfo(app.packageName),
          ),
      ],
    ];
  }
}
