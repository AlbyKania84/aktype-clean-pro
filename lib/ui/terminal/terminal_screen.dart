import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../access/access_widgets.dart';
import '../device/device_text.dart';
import '../theme.dart';
import '../widgets.dart';
import 'ready_commands.dart';
import 'terminal_controller.dart';
import 'terminal_log.dart';
import 'terminal_sheets.dart';

/// Menjalankan yang diketik lewat ADB, Shizuku, atau root. Hanya tombol
/// Jalankan di layar ini yang bisa memulai perintah.
class TerminalScreen extends StatefulWidget {
  const TerminalScreen({
    required this.repository,
    required this.onPermissions,
    super.key,
  });
  final CleanerRepository repository;
  final Future<void> Function() onPermissions;

  @override
  State<TerminalScreen> createState() => _TerminalScreenState();
}

class _TerminalScreenState extends State<TerminalScreen>
    with WidgetsBindingObserver {
  late final _terminal = TerminalController(widget.repository);
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();

  /// Tampilan yang ditahan selama pengguna membaca ke atas.
  List<_Row>? _frozen;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_followScroll);
    unawaited(_begin());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _terminal.dispose();
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Kuncinya bisa tertutup lagi setelah lama ditinggal.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_terminal.load());
  }

  Future<void> _begin() async {
    await _terminal.load();
    await _explain();
  }

  Future<void> _explain() async {
    final info = _terminal.info;
    if (!mounted || info == null || info.locked || info.noticeSeen) return;
    final lock = await showTerminalNotice(
      context,
      offerLock: info.hasPattern && !info.protected,
    );
    if (!mounted) return;
    if (lock == null) return Navigator.of(context).pop();
    await _terminal.acceptNotice();
    if (lock) await _protect(true);
  }

  void _followScroll() {
    final away = _scroll.hasClients && _scroll.offset > 24;
    if (away == (_frozen != null)) return;
    setState(() => _frozen = away ? _rows() : null);
  }

  void _toLatest() {
    setState(() => _frozen = null);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _say(String message) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(message)));

  void _fill(String text) {
    _input.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _focus.requestFocus();
  }

  void _insert(String text) {
    final now = _input.value;
    final at = now.selection.isValid
        ? now.selection
        : TextSelection.collapsed(offset: now.text.length);
    _input.value = TextEditingValue(
      text: now.text.replaceRange(at.start, at.end, text),
      selection: TextSelection.collapsed(offset: at.start + text.length),
    );
    _terminal.edited();
    _focus.requestFocus();
  }

  Future<void> _submit() async {
    final text = _input.text;
    if (_asking || _terminal.running != null || text.trim().isEmpty) return;
    _asking = true;
    try {
      final check = await _terminal.check(text);
      if (!mounted) return;
      if (check.refusal case final reason?) {
        _terminal.refuse(text.trim(), reason);
        return _toLatest();
      }
      final risky = check.risks.isNotEmpty || check.danger != null;
      if (risky) {
        final sure = await confirmCommand(
          context,
          check,
          root: _terminal.info?.root ?? false,
        );
        if (!sure || !mounted) return;
      }
      _input.clear();
      _toLatest();
      // Tidak ditunggu, supaya Hentikan langsung bisa dipakai.
      unawaited(_terminal.run(check.command, confirmed: risky));
    } on CleanerException catch (e) {
      if (mounted) _say(e.message);
    } finally {
      _asking = false;
    }
  }

  Future<void> _pasted(String text) async {
    final sure = await confirmPaste(context, text);
    if (sure && mounted) _fill(text.trim());
  }

  Future<void> _ready() async {
    final text = await pickReady(context, widget.repository);
    if (text != null && mounted) _fill(text);
  }

  Future<void> _history() async {
    final text = await pickHistory(
      context,
      _terminal.history,
      onClear: () => unawaited(_terminal.clearHistory()),
    );
    if (text != null && mounted) _fill(text);
  }

  void _browse({required bool older}) {
    final text = _terminal.browse(older: older, typed: _input.text);
    if (text != null) _fill(text);
  }

  Future<void> _protect(bool on) async {
    final problem = await _terminal.protect(on);
    if (!mounted) return;
    if (problem != null) return _say(problem);
    if (_terminal.info?.protected == on) {
      _say(on ? 'Terminal dilindungi pola' : 'Perlindungan dilepas');
    }
  }

  Future<void> _permissions() async {
    await widget.onPermissions();
    if (mounted) await _terminal.load();
  }

  /// Android menolak menyalin atau membagikan teks yang terlalu besar.
  static const _most = 200000;

  Future<void> _copy(String text) async {
    final cut = text.length > _most;
    await Clipboard.setData(
      ClipboardData(text: cut ? text.substring(text.length - _most) : text),
    );
    if (mounted) {
      _say(cut ? 'Terlalu panjang, bagian akhirnya disalin' : 'Disalin');
    }
  }

  Future<void> _share() async {
    final text = _terminal.log.copy;
    try {
      await widget.repository.shareText(
        text.length > _most ? text.substring(text.length - _most) : text,
      );
    } on CleanerException catch (e) {
      if (mounted) _say(e.message);
    }
  }

  Future<void> _leave() async {
    final sure = await askFirst(
      context,
      title: 'Hentikan dan keluar?',
      detail: 'Perintah yang sedang berjalan akan dihentikan.',
      action: 'Hentikan',
    );
    if (sure && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _terminal,
    builder: (context, _) {
      final info = _terminal.info;
      final root = info?.root ?? false;
      return PopScope(
        canPop: _terminal.running == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(_leave());
        },
        child: Scaffold(
          appBar: AppBar(
            toolbarHeight: 46 + MediaQuery.textScalerOf(context).scale(20),
            backgroundColor: root ? Neon.tint(Neon.orange, 0.22) : null,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Terminal'),
                Text(
                  routeText(info),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: root || info?.path == null
                        ? Neon.warning
                        : Neon.cyan,
                  ),
                ),
              ],
            ),
            actions: [if (info != null && !info.locked) _menu(info)],
          ),
          body: switch (info) {
            null =>
              _terminal.problem == null
                  ? const Center(
                      child: CircularProgressIndicator(
                        semanticsLabel: 'Memuat',
                      ),
                    )
                  : Padding(
                      padding: const EdgeInsets.all(16),
                      child: Notice(
                        text: _terminal.problem!,
                        action: 'Coba lagi',
                        onTap: _begin,
                      ),
                    ),
            TerminalInfo(locked: true) => _closed(),
            _ => _open(info),
          },
        ),
      );
    },
  );

  Widget _menu(TerminalInfo info) => PopupMenuButton<VoidCallback>(
    tooltip: 'Menu',
    color: Neon.surface,
    onSelected: (act) => act(),
    itemBuilder: (_) => [
      PopupMenuItem(
        value: () => unawaited(
          chooseTextSize(
            context,
            info.textSize,
            (size) => unawaited(_terminal.setTextSize(size)),
          ),
        ),
        child: const Text('Ukuran huruf'),
      ),
      PopupMenuItem(
        enabled: _terminal.log.blocks.isNotEmpty,
        value: () => unawaited(_copy(_terminal.log.copy)),
        child: const Text('Salin semua'),
      ),
      PopupMenuItem(
        enabled: _terminal.log.blocks.isNotEmpty,
        value: () => unawaited(_share()),
        child: const Text('Bagikan'),
      ),
      PopupMenuItem(
        value: () => unawaited(_protect(!info.protected)),
        child: Text(
          info.protected
              ? 'Lepas kunci pola'
              : 'Lindungi dengan kunci aplikasi',
        ),
      ),
    ],
  );

  Widget _closed() => SafeArea(
    top: false,
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const AccessHeadline(
          title: 'Terminal terkunci',
          detail: 'Buka dengan sidik jari atau pola kunci aplikasi.',
        ),
        NeonButton(
          label: 'Buka',
          color: Neon.cyan,
          onPressed: () async {
            await _terminal.unlock();
            await _explain();
          },
        ),
      ],
    ),
  );

  Widget _open(TerminalInfo info) => SafeArea(
    top: false,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Neon.surface,
              border: Border.symmetric(
                horizontal: BorderSide(color: Neon.line),
              ),
            ),
            child: _terminal.log.blocks.isEmpty
                ? _empty()
                : Stack(
                    children: [
                      Positioned.fill(child: _output(info.textSize.toDouble())),
                      if (_frozen != null)
                        Positioned(
                          right: 12,
                          bottom: 12,
                          child: FloatingActionButton.small(
                            tooltip: 'Ke baris terbaru',
                            backgroundColor: Neon.cyan,
                            foregroundColor: Neon.ink,
                            onPressed: _toLatest,
                            child: const Icon(Icons.arrow_downward),
                          ),
                        ),
                    ],
                  ),
          ),
        ),
        _actions(),
        _keys(),
        _entry(info.textSize.toDouble()),
      ],
    ),
  );

  Widget _empty() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Text(
        'Ketik perintah di bawah, atau pilih dari Siap pakai. Setara dengan '
        'adb shell di PC.',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    ),
  );

  List<_Row> _rows() => [
    for (final block in _terminal.log.blocks) ...[
      _Row(block, _Kind.command),
      if (block.dropped > 0) _Row(block, _Kind.dropped),
      for (final line in block.lines) _Row(block, _Kind.line, line),
      _Row(block, _Kind.footer),
    ],
  ];

  /// Daftar terbalik, jadi baris baru selalu terlihat tanpa menggulir.
  Widget _output(double size) {
    final rows = _frozen ?? _rows();
    return Align(
      alignment: Alignment.topCenter,
      child: ListView.builder(
        controller: _scroll,
        reverse: true,
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        itemCount: rows.length,
        itemBuilder: (context, index) =>
            _row(rows[rows.length - 1 - index], size),
      ),
    );
  }

  Widget _row(_Row row, double size) {
    final block = row.block;
    return switch (row.kind) {
      _Kind.command => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 2),
        child: Text(
          '\$ ${block.command}',
          style: monospace(size, color: Neon.cyan, weight: FontWeight.w700),
        ),
      ),
      _Kind.dropped => Text(
        '${block.dropped} baris terlama tidak ditampilkan lagi',
        style: _small(Neon.warning),
      ),
      _Kind.line => _line(row.line!, size),
      _Kind.footer => _footer(block),
    };
  }

  Widget _line(TermLine line, double size) {
    final base = monospace(size, color: line.error ? Neon.failure : Neon.text);
    return Text.rich(
      TextSpan(
        style: base,
        children: [
          for (final span in line.spans)
            TextSpan(
              text: span.text,
              style: span.color == null && !span.bold
                  ? null
                  : TextStyle(
                      color: span.color == null ? null : _ansi(span.color!),
                      fontWeight: span.bold ? FontWeight.w700 : null,
                    ),
            ),
        ],
      ),
    );
  }

  static Color _ansi(int color) => switch (color % 8) {
    1 => Neon.failure,
    2 || 6 => Neon.cyan,
    3 => Neon.careful,
    4 => Neon.blue,
    5 => Neon.violet,
    0 => Neon.textSoft,
    _ => Neon.text,
  };

  TextStyle _small(Color color) =>
      Theme.of(context).textTheme.bodyMedium!
          .copyWith(color: color, fontSize: 12.5);

  Widget _footer(TerminalBlock block) {
    final end = block.end;
    final notes = [
      ?block.note,
      ?block.refusal,
      ?end?.problem,
      if (end != null && (_terminal.info?.xiaomi ?? false))
        ?xiaomiHint(block.command, [
          for (final line in block.lines.toList().reversed.take(200)) line.text,
        ]),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final note in notes)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(note, style: _small(Neon.warning)),
            ),
          if (block.routeProblem)
            TextButton(
              onPressed: _permissions,
              child: const Text('Buka halaman Izin'),
            ),
          if (block.refusal == null)
            Row(
              children: [
                Expanded(
                  child: Text(
                    statusText(block, stopping: _terminal.stopping),
                    style: _small(
                      (end?.exitCode ?? 0) == 0 || (end?.stopped ?? false)
                          ? Neon.textSoft
                          : Neon.warning,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => _copy(block.copy),
                  child: const Text('Salin'),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _actions() {
    Widget action(String label, VoidCallback? act) => TextButton(
      onPressed: act,
      child: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        children: [
          Flexible(child: action('Siap pakai', _ready)),
          Flexible(child: action('Riwayat', _history)),
          const Spacer(),
          Flexible(
            child: action(
              'Kosongkan',
              _terminal.log.blocks.isEmpty
                  ? null
                  : () {
                      _terminal.clear();
                      _toLatest();
                    },
            ),
          ),
        ],
      ),
    );
  }

  Widget _keys() {
    Widget key(
      String label,
      VoidCallback act, {
      int flex = 2,
      String? name,
      IconData? icon,
    }) => Expanded(
      flex: flex,
      child: Semantics(
        button: true,
        label: name,
        excludeSemantics: name != null,
        onTap: act,
        child: Material(
          color: Neon.tint(Neon.textSoft, 0.10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(color: Neon.edge),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: act,
            child: SizedBox(
              height: 44,
              child: Center(
                child: icon != null
                    ? Icon(icon, size: 18, color: Neon.text)
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(label, style: monospace(14)),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Row(
        spacing: 5,
        children: [
          key(
            '',
            () => _browse(older: true),
            name: 'Perintah sebelumnya',
            icon: Icons.keyboard_arrow_up,
          ),
          key(
            '',
            () => _browse(older: false),
            name: 'Perintah berikutnya',
            icon: Icons.keyboard_arrow_down,
          ),
          for (final sign in const ['/', '-', '|', '~'])
            key(sign, () => _insert(sign)),
          key('Tab', () => _insert('\t'), flex: 3),
          key(
            'Ctrl+C',
            () => _terminal.running == null
                ? _input.clear()
                : unawaited(_terminal.stop()),
            flex: 5,
          ),
        ],
      ),
    );
  }

  Widget _entry(double size) {
    final running = _terminal.running != null;
    final color = running ? Neon.magenta : Neon.cyan;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: _input,
              focusNode: _focus,
              minLines: 1,
              maxLines: 4,
              // Bukan kolom banyak baris, supaya Enter berarti Jalankan.
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.send,
              textCapitalization: TextCapitalization.none,
              autocorrect: false,
              enableSuggestions: false,
              enableIMEPersonalizedLearning: false,
              smartDashesType: SmartDashesType.disabled,
              smartQuotesType: SmartQuotesType.disabled,
              style: monospace(size),
              inputFormatters: [
                PasteGuard(
                  onPaste: (text) => unawaited(_pasted(text)),
                  onEnter: () => unawaited(_submit()),
                ),
              ],
              onChanged: (_) => _terminal.edited(),
              onEditingComplete: () {},
              onSubmitted: (_) => unawaited(_submit()),
              decoration: InputDecoration(
                prefixText: '\$ ',
                prefixStyle: monospace(size, color: Neon.cyan),
                hintText: 'Perintah',
                hintStyle: monospace(size, color: Neon.textSoft),
                isDense: true,
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 104,
            height: 48,
            child: FilledButton(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                backgroundColor: color,
                foregroundColor: Neon.ink,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: running
                  ? (_terminal.stopping
                        ? null
                        : () => unawaited(_terminal.stop()))
                  : () => unawaited(_submit()),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(running ? 'Hentikan' : 'Jalankan'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum _Kind { command, dropped, line, footer }

class _Row {
  const _Row(this.block, this.kind, [this.line]);
  final TerminalBlock block;
  final _Kind kind;
  final TermLine? line;
}

/// Tempelan banyak baris tidak pernah langsung masuk ke kolom ketik.
class PasteGuard extends TextInputFormatter {
  PasteGuard({required this.onPaste, required this.onEnter});
  final ValueChanged<String> onPaste;
  final VoidCallback onEnter;

  static int _breaks(String text) => '\n'.allMatches(text).length;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final clean = newValue.copyWith(
      text: newValue.text.replaceAll('\r\n', '\n').replaceAll('\r', '\n'),
    );
    if (_breaks(clean.text) <= _breaks(oldValue.text)) return newValue;
    if (clean.text.length == oldValue.text.length + 1) {
      onEnter();
    } else {
      onPaste(clean.text);
    }
    return oldValue;
  }
}

String routeText(TerminalInfo? info) {
  final path = info?.path;
  if (info == null) return 'Membaca jalur';
  if (path == null) return 'Belum ada jalur yang aktif';
  final name = switch (path) {
    ShellPath.adb => 'ADB nirkabel',
    ShellPath.shizuku => 'Shizuku',
    ShellPath.root => 'su',
  };
  return info.root ? '$name, sebagai root' : '$name, sebagai shell';
}

String _duration(int ms) {
  if (ms < 10000) return '${decimal(ms / 1000, 1)} detik';
  final seconds = ms ~/ 1000;
  if (seconds < 60) return '$seconds detik';
  return '${seconds ~/ 60} menit ${seconds % 60} detik';
}

String statusText(TerminalBlock block, {bool stopping = false}) {
  final end = block.end;
  if (end == null) {
    if (stopping) return 'Menghentikan';
    if (block.connecting) return 'Menyambungkan';
    final ms = DateTime.now().difference(block.started!).inMilliseconds;
    return 'Berjalan ${_duration(ms ~/ 1000 * 1000)}, ${block.total} baris';
  }
  final time = _duration(end.durationMs);
  if (end.stopped) return 'Dihentikan setelah $time';
  final code = end.exitCode;
  if (code == null) return 'Terputus setelah $time';
  return code == 0
      ? 'Selesai dalam $time'
      : 'Selesai dalam $time, kode keluar $code';
}
