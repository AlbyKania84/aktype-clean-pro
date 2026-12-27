import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../device/device_text.dart';
import '../theme.dart';
import '../widgets.dart';
import 'access_widgets.dart';
import 'problem_notice.dart';

/// Mengunci aplikasi dengan sidik jari atau pola. Polanya digambar di layar
/// Android sendiri dan tidak pernah sampai ke sini.
class LockTab extends StatefulWidget {
  const LockTab({required this.repository, super.key});
  final CleanerRepository repository;

  @override
  State<LockTab> createState() => _LockTabState();
}

class _LockTabState extends State<LockTab> with WidgetsBindingObserver {
  final _search = TextEditingController();
  LockOverview? _found;
  String? _problem;
  bool _working = false;

  CleanerRepository get _repository => widget.repository;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _search.addListener(() => setState(() {}));
    unawaited(_load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _search.dispose();
    super.dispose();
  }

  /// Izinnya biasanya baru berubah setelah kembali dari Setelan.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_working) unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final found = await _repository.lockOverview();
      if (mounted) setState(() => _found = found);
    } on CleanerException catch (e) {
      if (mounted) setState(() => _problem = e.message);
    }
  }

  Future<void> _run(Future<String?> Function() act) async {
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
      _working = false;
      _problem = problem;
    });
  }

  Future<void> _ask(LockAsk ask) => _run(() async {
    await _repository.lockAsk(ask);
    return null;
  });

  Future<void> _remove() async {
    final sure = await askFirst(
      context,
      title: 'Hapus pola?',
      detail: 'Kunci aplikasi ikut mati. Daftar aplikasinya tetap disimpan.',
      action: 'Hapus',
    );
    if (sure) await _run(_repository.removeLockPattern);
  }

  static Widget _gap(Widget child) =>
      Padding(padding: const EdgeInsets.only(bottom: 12), child: child);

  @override
  Widget build(BuildContext context) {
    final found = _found;
    final rows = found == null
        ? [
            const SizedBox(height: 40),
            if (_problem case final problem?)
              ProblemNotice(problem)
            else
              const Center(
                child: CircularProgressIndicator(semanticsLabel: 'Memuat'),
              ),
          ]
        : !found.mayChange
        ? _closed()
        : _open(found);
    return AbsorbPointer(
      absorbing: _working,
      child: ListView.builder(
        key: const PageStorageKey('kunci'),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 28).aboveNav(context),
        itemCount: rows.length,
        itemBuilder: (context, index) => rows[index],
      ),
    );
  }

  List<Widget> _closed() => [
    const AccessHeadline(
      title: 'Pengaturan kunci tertutup',
      detail: 'Buka dengan sidik jari atau pola untuk mengubahnya.',
    ),
    if (_problem case final problem?) _gap(ProblemNotice(problem)),
    NeonButton(
      label: 'Buka',
      color: Neon.cyan,
      onPressed: () => _ask(LockAsk.verify),
    ),
    const SizedBox(height: 8),
    TextButton(
      onPressed: () => _ask(LockAsk.reset),
      child: const Text('Lupa pola'),
    ),
  ];

  static (String, String) _step(LockNeed need) => switch (need) {
    LockNeed.usage => (
      'Akses penggunaan',
      'Untuk mengetahui aplikasi yang sedang dibuka',
    ),
    LockNeed.overlay => (
      'Tampil di atas aplikasi lain',
      'Untuk menutup aplikasi yang dikunci',
    ),
    LockNeed.notifications => (
      'Notifikasi',
      'Tanda bahwa kuncinya sedang menyala',
    ),
    LockNeed.battery => (
      'Tanpa batas baterai',
      'Supaya HP tidak mematikan kuncinya',
    ),
    LockNeed.popup => (
      'Jendela pop-up saat berjalan di latar belakang',
      'Untuk sidik jari. Tanpa ini hanya pola yang muncul',
    ),
    LockNeed.autostart => (
      'Autostart',
      'Supaya kunci menyala lagi setelah HP dinyalakan ulang',
    ),
  };

  List<Widget> _open(LockOverview found) {
    final text = Theme.of(context).textTheme;
    final count = found.apps
        .where((app) => app.locked && app.exempt == null)
        .length;
    final missing = found.steps.any(
      (step) => step.required && step.done == false,
    );
    final stopped = found.enabled && count > 0 && !found.running && !missing;
    final query = _search.text.trim().toLowerCase();
    final shown = [
      for (final app in found.apps)
        if (app.label.toLowerCase().contains(query) ||
            app.packageName.toLowerCase().contains(query))
          app,
    ]..sort((a, b) => (a.locked ? 0 : 1).compareTo(b.locked ? 0 : 1));
    return [
      AccessHeadline(
        title: found.enabled
            ? '$count aplikasi dikunci'
            : 'Kunci aplikasi mati',
        detail:
            'Ini penghalang, bukan enkripsi. Isi aplikasi bisa terlihat '
            'sekejap, notifikasinya tetap tampil, dan orang yang bisa '
            'menghentikan atau mencopot Aktype Clean Pro bisa melewatinya.',
      ),
      if (_problem case final problem?) _gap(ProblemNotice(problem)),
      if (found.enabled && missing)
        _gap(
          const Notice(
            text:
                'Kuncinya tidak bekerja karena ada izin wajib yang mati. '
                'Periksa daftar izin di bawah.',
          ),
        ),
      if (stopped)
        _gap(
          Notice(
            text: 'Kuncinya sedang tidak berjalan.',
            action: 'Nyalakan lagi',
            onTap: () => _run(() => _repository.setLockEnabled(true)),
          ),
        ),
      if (!found.phoneSecure)
        _gap(
          const Notice(
            text:
                'Pasang kunci layar HP dulu di Setelan. Itu satu-satunya cara '
                'mengganti pola yang lupa.',
          ),
        ),
      if (!found.hasPattern)
        _gap(
          NeonButton(
            label: 'Buat pola',
            color: Neon.cyan,
            onPressed: () => _ask(LockAsk.create),
          ),
        )
      else ...[
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          title: const Text('Kunci aplikasi'),
          value: found.enabled,
          onChanged: (on) => _run(() => _repository.setLockEnabled(on)),
        ),
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          title: const Text('Sidik jari'),
          subtitle: found.fingerprintReady
              ? null
              : const Text('Belum ada sidik jari yang terdaftar di HP'),
          value: found.useFingerprint && found.fingerprintReady,
          onChanged: found.fingerprintReady
              ? (on) => _run(() => _repository.setLockOptions(on, found.delay))
              : null,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
          child: Text('Kunci lagi setelah ditinggal', style: text.bodyLarge),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (delay, label) in const [
              (LockDelay.atOnce, 'Langsung'),
              (LockDelay.oneMinute, '1 menit'),
              (LockDelay.fiveMinutes, '5 menit'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: found.delay == delay,
                onSelected: (_) => _run(
                  () => _repository.setLockOptions(found.useFingerprint, delay),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            TextButton(
              onPressed: () => _ask(LockAsk.create),
              child: const Text('Ganti pola'),
            ),
            TextButton(onPressed: _remove, child: const Text('Hapus pola')),
          ],
        ),
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
        child: Text('Izin yang dibutuhkan', style: text.titleMedium),
      ),
      for (final step in found.steps)
        LinkRow(
          title: _step(step.need).$1,
          detail: step.done == null
              ? '${_step(step.need).$2}. Keadaannya: $refused'
              : _step(step.need).$2,
          value: switch (step.done) {
            true => 'Aktif',
            false => step.required ? 'Wajib' : 'Belum',
            null => 'Periksa',
          },
          onTap: () => _repository.openLockSetting(step.need),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
        child: Text('Aplikasi', style: text.titleMedium),
      ),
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
      const SizedBox(height: 8),
      for (final app in shown)
        AccessRow(
          repository: _repository,
          packageName: app.packageName,
          label: app.label,
          detail: app.exempt == null ? '' : 'Tidak dikunci: ${app.exempt}',
          trailing: app.exempt != null
              ? null
              : MergeSemantics(
                  child: Semantics(
                    label: 'Kunci ${app.label}',
                    child: Switch(
                      value: app.locked,
                      onChanged: (on) => _run(
                        () => _repository.setAppLocked(app.packageName, on),
                      ),
                    ),
                  ),
                ),
        ),
    ];
  }
}
