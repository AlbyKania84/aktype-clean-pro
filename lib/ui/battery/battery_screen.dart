import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../../util/format.dart';
import '../device/device_text.dart';
import '../device/tab_strip.dart';
import '../game/game_text.dart';
import '../theme.dart';
import '../widgets.dart';
import 'battery_text.dart';
import 'current_chart.dart';

/// Arus saat ini, dan perkiraan kesehatan dari pengisian yang benar terukur.
class BatteryScreen extends StatefulWidget {
  const BatteryScreen({required this.repository, super.key});
  final CleanerRepository repository;

  @override
  State<BatteryScreen> createState() => _BatteryScreenState();
}

class _BatteryScreenState extends State<BatteryScreen>
    with WidgetsBindingObserver {
  int _tab = 0;
  BatteryLive? _now;
  BatteryHealth? _health;
  LearnedBattery? _learned;
  String? _learnedProblem;
  bool _asking = false;
  final _amps = <int?>[];
  Timer? _timer;
  bool _reading = false;
  int _ticks = 0;

  CleanerRepository get _repository => widget.repository;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadLearned();
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Garisnya tidak disambung melewati waktu yang tidak dibaca.
      _amps.clear();
      _start();
    } else {
      _timer?.cancel();
    }
  }

  void _start() {
    _timer?.cancel();
    _read();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _read());
  }

  Future<void> _loadLearned() async {
    try {
      final found = await _repository.learnedCapacity();
      if (mounted) setState(() => _learned = found);
    } on CleanerException {
      // Barisnya tidak ditampilkan.
    }
  }

  /// Diketuk pengguna, jadi jalurnya boleh dinyalakan sebentar.
  Future<void> _askLearned() async {
    if (_asking) return;
    setState(() {
      _asking = true;
      _learnedProblem = null;
    });
    LearnedBattery? found;
    String? problem;
    try {
      found = await _repository.learnedCapacity(startedByUser: true);
    } on CleanerException catch (e) {
      problem = e.message;
    }
    if (!mounted) return;
    setState(() {
      _asking = false;
      _learnedProblem = problem;
      if (problem == null) _learned = found ?? LearnedBattery(asleep: false);
    });
  }

  Future<void> _read() async {
    if (_reading) return;
    _reading = true;
    try {
      _now = await _repository.batteryLive();
      if (_tab == 1 && (_health == null || (_ticks++).isEven)) {
        _health = await _repository.batteryHealth();
      }
    } on CleanerException {
      _now = null;
    } finally {
      _reading = false;
    }
    _amps.add(_now?.milliAmps);
    if (_amps.length > CurrentChart.seconds + 1) _amps.removeAt(0);
    if (mounted) setState(() {});
  }

  void _show(int tab) {
    setState(() => _tab = tab);
    if (tab == 1) _use(_repository.batteryHealth);
  }

  Future<void> _use(Future<BatteryHealth> Function() ask) async {
    try {
      final health = await ask();
      if (mounted) setState(() => _health = health);
    } on CleanerException catch (e) {
      _say(e.message);
    }
  }

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Info baterai')),
    body: GameBody(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: TabStrip(
              labels: const ['Sekarang', 'Kesehatan'],
              selected: _tab,
              onSelect: _show,
            ),
          ),
          Expanded(
            child: ListView(
              key: ValueKey(_tab),
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 32),
              children: _tab == 0 ? _current() : _healthTab(),
            ),
          ),
        ],
      ),
    ),
  );

  // Sekarang

  List<Widget> _current() {
    final now = _now;
    if (now == null) {
      return const [Center(child: CircularProgressIndicator())];
    }
    final text = Theme.of(context).textTheme;
    final amps = now.milliAmps;
    final volts = now.milliVolts;
    final percent = now.percent;
    return [
      if (amps == null)
        Text('Arus tidak dibuka oleh HP ini', style: text.headlineSmall)
      else
        _Big('${amps > 0 ? '+' : ''}${decimal(amps, 0)}', 'mA'),
      const SizedBox(height: 4),
      Text(
        '${stateText(now)}${percent == null ? '' : ', $percent%'}',
        style: text.bodyMedium,
      ),
      const SizedBox(height: 22),
      if (_amps.nonNulls.isNotEmpty) ...[
        CurrentChart(values: List.of(_amps)),
        const SizedBox(height: 20),
      ],
      InfoLine(
        label: 'Tegangan',
        value: volts == null ? null : '${decimal(volts / 1000, 3)} V',
      ),
      InfoLine(
        label: (amps ?? (now.plugged ? 1 : -1)) >= 0
            ? 'Daya ke baterai'
            : 'Daya terpakai',
        value: volts == null || amps == null
            ? null
            : '${decimal(volts * amps.abs() / 1e6, 1)} W',
      ),
      InfoLine(
        label: 'Suhu',
        value: now.tenthsCelsius == null
            ? null
            : '${decimal(now.tenthsCelsius! / 10, 1)} °C',
      ),
      InfoLine(label: 'Sumber daya', value: sourceText(now)),
      InfoLine(label: 'Status dari Android', value: healthText(now.health)),
      InfoLine(label: 'Jenis', value: now.technology),
      const SizedBox(height: 14),
      Text(
        'Arus ini adalah arus bersih di baterai, bukan keluaran pengisi daya. '
        'Tanda + berarti mengisi, tanda − berarti dipakai.',
        style: text.bodyMedium,
      ),
    ];
  }

  // Kesehatan

  List<Widget> _healthTab() {
    final health = _health;
    if (health == null) {
      return const [Center(child: CircularProgressIndicator())];
    }
    final text = Theme.of(context).textTheme;
    final capacity = health.capacityMah;
    final design = health.designMah;
    final percent = capacity == null || design == null
        ? null
        : (capacity * 100 / design).round();
    final learned = _learned;
    final running = health.running;
    return [
      if (percent != null)
        _Big('$percent%', '')
      else
        Text(
          capacity == null ? 'Belum terukur' : '$capacity mAh',
          style: text.headlineSmall?.copyWith(
            fontSize: 34,
            fontWeight: FontWeight.w700,
          ),
        ),
      const SizedBox(height: 4),
      Text(
        capacity == null
            ? 'Butuh 3 sesi isi daya yang sah, baru ada ${health.valid}. Tiap '
                  'sesi harus naik paling sedikit 40% tanpa dicabut.'
            : design == null
            ? 'Perkiraan kapasitas sekarang. Isi kapasitas saat baru untuk '
                  'melihat kesehatannya.'
            : 'Sekitar $capacity dari $design mAh saat baru',
        style: text.bodyMedium,
      ),
      if (percent != null && percent >= 40 && percent <= 60) ...[
        const SizedBox(height: 12),
        const Notice(
          text:
              'Baterai dua sel di sebagian HP hanya melaporkan separuh '
              'arusnya, jadi angka sekitar 50% bisa berarti baterainya baik.',
        ),
      ],
      const SizedBox(height: 18),
      if (running != null)
        Text(
          'Mengukur, dari ${running.fromPercent}% ke ${running.percent}%',
          style: text.titleMedium,
        )
      else if (health.problem != null)
        Notice(text: health.problem!),
      const SizedBox(height: 12),
      running == null
          ? NeonButton(label: 'Mulai ukur', color: Neon.cyan, onPressed: _begin)
          : NeonButton(
              label: 'Hentikan',
              color: Neon.blue,
              onPressed: _repository.stopCharge,
            ),
      const SizedBox(height: 10),
      Text(
        running == null
            ? 'Sambungkan pengisi daya saat baterai 58% atau kurang, lalu '
                  'biarkan mengisi. Pengukuran berhenti sendiri saat dicabut '
                  'atau penuh.'
            : 'Biarkan tersambung. HP boleh dipakai dan layarnya boleh mati.',
        style: text.bodyMedium,
      ),
      const SizedBox(height: 20),
      InkWell(
        onTap: _askDesign,
        child: InfoLine(
          label: 'Kapasitas saat baru',
          value: design == null
              ? 'Isi sendiri'
              : '$design mAh${health.designChosen ? ', diisi sendiri' : ''}',
        ),
      ),
      if (learned != null && learned.asleep) ...[
        InkWell(
          onTap: _asking ? null : _askLearned,
          child: InfoLine(
            label: 'Menurut Android',
            value: _asking ? 'Membaca…' : 'Ketuk untuk membaca',
          ),
        ),
        if (_learnedProblem != null) ...[
          Notice(text: _learnedProblem!),
          const SizedBox(height: 12),
        ],
      ] else if (learned != null)
        InfoLine(
          label: 'Menurut Android',
          value: learned.last == null
              ? null
              : '${learned.last} mAh'
                    '${learned.min == null || learned.max == null || learned.min == learned.max ? '' : ' (${learned.min} sampai ${learned.max})'}',
        ),
      InfoLine(
        label: 'Jumlah siklus isi ulang',
        value: _now?.cycles == null ? null : '${_now!.cycles}',
      ),
      InfoLine(label: 'Sesi yang sah', value: '${health.valid}'),
      if (health.discarded > 0)
        InfoLine(label: 'Sesi yang dibuang', value: '${health.discarded}'),
      const SizedBox(height: 14),
      Text(
        'Angka ini perkiraan dari pengisian di HP ini, bukan data pabrik. '
        'Yang dipakai adalah nilai tengah dari paling banyak 10 sesi terakhir. '
        'Sesi yang hasilnya tidak masuk akal dibuang.',
        style: text.bodyMedium,
      ),
      if (health.runs.isNotEmpty) ...[
        const SizedBox(height: 24),
        Text('Sesi yang dipakai', style: text.titleMedium),
        const SizedBox(height: 8),
        for (final run in health.runs) _RunRow(run),
        const SizedBox(height: 8),
        Center(
          child: TextButton(
            onPressed: _clear,
            style: TextButton.styleFrom(foregroundColor: Neon.magenta),
            child: const Text('Hapus semua sesi'),
          ),
        ),
      ],
    ];
  }

  Future<void> _begin() async {
    try {
      final problem = await _repository.startCharge();
      if (problem != null) return _say(problem);
    } on CleanerException catch (e) {
      return _say(e.message);
    }
    await _use(_repository.batteryHealth);
  }

  Future<void> _clear() async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Neon.surface,
        title: const Text('Hapus semua sesi?'),
        content: const Text(
          'Kesehatan baterai harus diukur lagi dari awal. Sesi yang dihapus '
          'tidak bisa dikembalikan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: Neon.magenta),
            child: const Text('Hapus sesi'),
          ),
        ],
      ),
    );
    if (approved == true) await _use(_repository.clearCharges);
  }

  Future<void> _askDesign() async {
    final chosen = await showDialog<_Design>(
      context: context,
      builder: (_) => _DesignDialog(
        current: _health?.designMah,
        chosen: _health?.designChosen ?? false,
      ),
    );
    if (chosen != null) {
      await _use(() => _repository.setDesignCapacity(chosen.milliAmpHours));
    }
  }
}

class _Big extends StatelessWidget {
  const _Big(this.value, this.unit);
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            value,
            style: text.displayLarge?.copyWith(
              fontSize: 60,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
              shadows: [
                Shadow(
                  color: Neon.cyan.withValues(alpha: 0.45),
                  blurRadius: 22,
                ),
              ],
            ),
          ),
          if (unit.isNotEmpty) ...[
            const SizedBox(width: 8),
            Text(unit, style: text.headlineSmall),
          ],
        ],
      ),
    );
  }
}

class _RunRow extends StatelessWidget {
  const _RunRow(this.run);
  final ChargeRun run;

  @override
  Widget build(BuildContext context) {
    final soft = Theme.of(context).textTheme.bodyMedium;
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Neon.line)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(formatMoment(run.endedMs), style: soft),
            Text(
              '${run.fromPercent}% ke ${run.toPercent}%, '
              '${run.milliAmpHours} mAh',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Neon.text,
              ),
            ),
            Text(methodText(run.method), style: soft),
          ],
        ),
      ),
    );
  }
}

class _Design {
  const _Design(this.milliAmpHours);

  /// Null kembali ke nilai dari HP.
  final int? milliAmpHours;
}

class _DesignDialog extends StatefulWidget {
  const _DesignDialog({required this.current, required this.chosen});
  final int? current;
  final bool chosen;

  @override
  State<_DesignDialog> createState() => _DesignDialogState();
}

class _DesignDialogState extends State<_DesignDialog> {
  late final _field = TextEditingController(
    text: widget.current?.toString() ?? '',
  );
  String? _problem;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _save() {
    final value = int.tryParse(_field.text);
    if (value == null || value < 500 || value > 30000) {
      setState(() => _problem = 'Isi antara 500 dan 30000 mAh');
      return;
    }
    Navigator.of(context).pop(_Design(value));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: Neon.surface,
    scrollable: true,
    title: const Text('Kapasitas saat baru'),
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Lihat di kotak HP atau halaman spesifikasi pembuatnya. Pakai angka '
          'typical bila ada dua.',
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _field,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(5),
          ],
          decoration: InputDecoration(suffixText: 'mAh', errorText: _problem),
          onSubmitted: (_) => _save(),
        ),
      ],
    ),
    actions: [
      if (widget.chosen)
        TextButton(
          onPressed: () => Navigator.of(context).pop(const _Design(null)),
          child: const Text('Pakai nilai HP'),
        ),
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Batal'),
      ),
      TextButton(onPressed: _save, child: const Text('Simpan')),
    ],
  );
}
