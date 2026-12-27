import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../../util/format.dart';
import '../device/device_text.dart';
import '../device/tab_strip.dart';
import '../theme.dart';
import '../widgets.dart';
import 'access_screen.dart';
import 'access_widgets.dart';
import 'load_text.dart';
import 'prevented_screen.dart';
import 'problem_notice.dart';

/// RAM, CPU, dan layanan tiap aplikasi, dibaca hanya selama layarnya terlihat.
class RunningScreen extends StatefulWidget {
  const RunningScreen({required this.repository, super.key});
  final CleanerRepository repository;

  @override
  State<RunningScreen> createState() => _RunningScreenState();
}

class _RunningScreenState extends State<RunningScreen>
    with WidgetsBindingObserver {
  static const _every = Duration(seconds: 3);

  final _load = ValueNotifier<LoadOverview?>(null);
  Timer? _timer;
  bool _reading = false;
  bool _covered = false;
  String? _problem;

  CleanerRepository get _repository => widget.repository;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _begin();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _load.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!_covered) _begin();
    } else {
      _timer?.cancel();
    }
  }

  void _begin() {
    _timer?.cancel();
    unawaited(_read());
    _timer = Timer.periodic(_every, (_) {
      // Jalur yang belum tersambung menunggu ketukan, bukan dicoba terus.
      if (_load.value?.asleep != true) unawaited(_read());
    });
  }

  Future<void> _read({bool byUser = false}) async {
    if (_reading) return;
    _reading = true;
    if (byUser) setState(() {});
    String? problem;
    LoadOverview? found;
    try {
      found = await _repository.appLoads(startedByUser: byUser);
      if (byUser) problem = found.problem;
    } on CleanerException catch (e) {
      problem = e.message;
    } finally {
      _reading = false;
    }
    if (!mounted) return;
    if (found != null) _load.value = found;
    setState(() => _problem = problem);
  }

  Future<void> _openAccess(AppLoad app) async {
    _covered = true;
    _timer?.cancel();
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            AccessScreen(repository: _repository, search: app.packageName),
      ),
    );
    _covered = false;
    if (mounted) _begin();
  }

  void _openPrevented() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => PreventedScreen(
        repository: _repository,
        loads: _load,
        onChanged: _read,
      ),
    ),
  );

  void _open(AppLoad app) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => RunningAppScreen(
        repository: _repository,
        app: app,
        loads: _load,
        onAccess: () => _openAccess(app),
        onStopped: _read,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final load = _load.value;
    return Scaffold(
      appBar: AppBar(title: const Text('Aplikasi berjalan')),
      body: load == null
          ? _problem == null
                ? const Center(
                    child: CircularProgressIndicator(semanticsLabel: 'Memuat'),
                  )
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Notice(
                        text: _problem!,
                        action: 'Coba lagi',
                        onTap: () => _read(byUser: true),
                      ),
                    ],
                  )
          : SwipeTabs(
              labels: const ['RAM', 'CPU', 'Layanan'],
              onSelect: (_) {},
              page: (context, tab) => _page(load, tab),
            ),
    );
  }

  Widget _page(LoadOverview load, int tab) {
    final apps = sortLoads(load.apps, tab);
    return ListView.builder(
      key: PageStorageKey(tab),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 28).aboveNav(context),
      itemCount: apps.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) return _head(load);
        final app = apps[index - 1];
        final ram = formatBytes(app.ownBytes);
        final cpu = 'CPU ${cpuText(app.cpuPercent)}';
        final count = app.services?.length;
        final services = count == null ? '' : ', $count layanan';
        return AccessRow(
          key: ValueKey(app.packageName),
          repository: _repository,
          packageName: app.packageName,
          label: app.label,
          detail: switch (tab) {
            1 => 'RAM $ram$services',
            2 => 'RAM $ram, $cpu',
            _ => '$cpu$services',
          },
          trailing: Text(
            switch (tab) {
              1 => cpuText(app.cpuPercent),
              2 => count == null ? '' : '$count',
              _ => ram,
            },
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          onTap: () => _open(app),
        );
      },
    );
  }

  Widget _head(LoadOverview load) {
    final parts = memoryParts(load);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AccessHeadline(
          title: '${formatBytes(load.freeBytes)} RAM kosong',
          detail: 'Dari ${formatBytes(load.totalBytes)}',
        ),
        if (load.asleep || _problem != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Notice(
              text:
                  _problem ??
                  'Daftar aplikasinya belum dibaca karena jalurnya belum '
                      'tersambung.',
              action: _reading ? 'Membaca' : 'Baca sekarang',
              onTap: () => _read(byUser: true),
            ),
          ),
        if (load.prevented.isNotEmpty)
          LinkRow(
            title: 'Dicegah menyala',
            detail: 'Lihat dan izinkan lagi',
            value: '${load.prevented.length}',
            onTap: _openPrevented,
          ),
        if (load.apps.isNotEmpty) ...[
          ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                height: 12,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (bytes, color) in [
                      (parts.apps, Neon.cyan),
                      (parts.system, Neon.violet),
                      (load.freeBytes, Neon.line),
                    ])
                      Expanded(
                        flex: bytes ~/ 1000000 + 1,
                        child: ColoredBox(color: color),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 18,
            runSpacing: 4,
            children: [
              _Legend('Aplikasi ${formatBytes(parts.apps)}', Neon.cyan),
              _Legend(
                'Sistem dan bersama ${formatBytes(parts.system)}',
                Neon.violet,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              'RAM tiap aplikasi adalah miliknya sendiri (RSS tanpa bagian '
              'bersama). CPU adalah bagian dari seluruh inti selama beberapa '
              'detik terakhir.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ],
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Flexible(child: Text(text)),
    ],
  );
}

/// Layanan satu aplikasi dan tombol menghentikannya.
class RunningAppScreen extends StatefulWidget {
  const RunningAppScreen({
    required this.repository,
    required this.app,
    required this.loads,
    required this.onAccess,
    required this.onStopped,
    super.key,
  });
  final CleanerRepository repository;
  final AppLoad app;
  final ValueNotifier<LoadOverview?> loads;
  final Future<void> Function() onAccess;
  final Future<void> Function() onStopped;

  @override
  State<RunningAppScreen> createState() => _RunningAppScreenState();
}

class _RunningAppScreenState extends State<RunningAppScreen> {
  bool _stopping = false;
  String? _result;
  bool _restarted = false;

  Future<void> _stop({required bool forGood}) async {
    final label = widget.app.label;
    final sure = await askFirst(
      context,
      title: forGood ? 'Hentikan dan cegah $label?' : 'Hentikan $label?',
      detail:
          'Pekerjaan yang belum disimpan bisa hilang. $label tidak menerima '
          'notifikasi sampai Anda membukanya lagi.'
          '${forGood ? '\n\nAutostart, latar belakang, dan prioritasnya juga '
                    'dibatasi, jadi setelah dibuka pun notifikasinya bisa '
                    'terlambat. Bisa dikembalikan dari Dicegah menyala.' : ''}',
      action: 'Hentikan',
    );
    if (!sure || !mounted) return;
    setState(() {
      _stopping = true;
      _result = null;
      _restarted = false;
    });
    String result;
    var restarted = false;
    try {
      final name = widget.app.packageName;
      final report = forGood
          ? await widget.repository.stopForGood(name)
          : await widget.repository.stopApp(name);
      restarted = report.outcome == StopOutcome.restarted;
      result = switch (report.outcome) {
        StopOutcome.stopped => '$label sudah berhenti.',
        StopOutcome.restarted =>
          '$label sempat berhenti, lalu menyala lagi dengan sendirinya.',
        StopOutcome.failed => 'Tidak berhasil: ${report.reason}',
      };
      result = [result, ...report.unapplied].join('\n');
    } on CleanerException catch (e) {
      result = 'Tidak berhasil: ${e.message}';
    }
    await widget.onStopped();
    if (!mounted) return;
    setState(() {
      _stopping = false;
      _result = result;
      _restarted = restarted;
    });
  }

  Future<void> _hide() async {
    final label = widget.app.label;
    final sure = await askFirst(
      context,
      title: 'Sembunyikan $label?',
      detail:
          '$label dinonaktifkan: hilang dari menu, berhenti total, dan tidak '
          'menerima notifikasi. Datanya tetap ada. Tampilkan lagi lewat Izin '
          'aplikasi, dan lakukan itu sebelum mencopot Aktype Clean Pro.',
      action: 'Sembunyikan',
    );
    if (!sure || !mounted) return;
    setState(() => _stopping = true);
    String? problem;
    try {
      problem = await widget.repository.setAppHidden(
        widget.app.packageName,
        true,
      );
    } on CleanerException catch (e) {
      problem = e.message;
    }
    await widget.onStopped();
    if (!mounted) return;
    setState(() {
      _stopping = false;
      _restarted = problem != null;
      _result = problem ?? '$label disembunyikan.';
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.app.label)),
    body: ValueListenableBuilder(
      valueListenable: widget.loads,
      builder: (context, load, _) {
        final now = load?.apps
            .where((app) => app.packageName == widget.app.packageName)
            .firstOrNull;
        final text = Theme.of(context).textTheme;
        final locked = widget.app.stopLocked;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 28).aboveNav(context),
          children: [
            AccessHeadline(
              title: now == null
                  ? 'Tidak sedang berjalan'
                  : '${formatBytes(now.ownBytes)} RAM, '
                        'CPU ${cpuText(now.cpuPercent)}',
              detail: [
                if (widget.app.packageName != systemGroup)
                  widget.app.packageName,
                if (now != null) '${now.processes} proses',
              ].join('\n'),
            ),
            if (_result case final result?) ...[
              ProblemNotice(result),
              if (_restarted)
                TextButton(
                  onPressed: _stopping ? null : _hide,
                  child: const Text('Sembunyikan aplikasi ini'),
                ),
              const SizedBox(height: 12),
            ],
            if (now != null && widget.app.packageName != systemGroup) ...[
              Text(switch (now.services?.length) {
                null => 'Layanan: $refused',
                0 => 'Tidak ada layanan yang berjalan',
                final count => '$count layanan',
              }, style: text.titleMedium),
              const SizedBox(height: 8),
              for (final service in now.services ?? const <ServiceLoad>[])
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: Neon.line)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(service.name, style: text.bodyLarge),
                      Text(
                        '${service.foreground ? 'Latar depan' : 'Latar belakang'}'
                        ', sudah ${runningTime(service.runningMs)}',
                        style: text.bodyMedium,
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
            ],
            if (widget.app.packageName != systemGroup)
              LinkRow(
                title: 'Izin aplikasi',
                detail: 'Autostart, jaringan, dan sembunyikan',
                value: '',
                onTap: widget.onAccess,
              ),
            const SizedBox(height: 12),
            if (locked != null)
              Text('Tidak bisa dihentikan: $locked', style: text.bodyMedium)
            else if (now != null) ...[
              NeonButton(
                label: _stopping ? 'Menghentikan' : 'Hentikan sekarang',
                color: Neon.orange,
                onPressed: _stopping ? null : () => _stop(forGood: false),
              ),
              const SizedBox(height: 12),
              NeonButton(
                label: 'Hentikan dan cegah menyala lagi',
                color: Neon.magenta,
                onPressed: _stopping ? null : () => _stop(forGood: true),
              ),
            ],
          ],
        );
      },
    ),
  );
}
