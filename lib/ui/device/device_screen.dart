import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../../util/format.dart';
import '../theme.dart';
import '../widgets.dart';
import 'device_text.dart';

enum _Tab {
  cpu('CPU'),
  memory('Memori'),
  battery('Baterai'),
  display('Layar'),
  system('Sistem');

  const _Tab(this.label);
  final String label;
}

/// Info HP. Tidak butuh jalur pembersih dan tidak mengubah apa pun.
class DeviceScreen extends StatefulWidget {
  const DeviceScreen({required this.repository, super.key});
  final CleanerRepository repository;

  @override
  State<DeviceScreen> createState() => _DeviceScreenState();
}

class _DeviceScreenState extends State<DeviceScreen>
    with WidgetsBindingObserver {
  _Tab _tab = _Tab.cpu;
  DeviceDetails? _details;
  String? _problem;
  List<StorageVolumeInfo>? _volumes;
  CpuLive? _cpu;
  MemoryLive? _memory;
  BatteryLive? _battery;
  DisplayLive? _display;
  SensorLive? _sensor;
  int? _uptime;

  Timer? _timer;
  StreamSubscription<SensorLive>? _sensors;
  bool _reading = false;

  CleanerRepository get _repository => widget.repository;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      state == AppLifecycleState.resumed ? _start() : _stop();

  Future<void> _load() async {
    try {
      final details = await _repository.deviceDetails();
      if (mounted) setState(() => _details = details);
    } on CleanerException catch (e) {
      if (mounted) setState(() => _problem = e.message);
    }
  }

  /// Hanya tab yang terlihat yang dibaca, sekitar sekali sedetik.
  void _start() {
    _stop();
    _read();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _read());
    if (_tab == _Tab.system) {
      _sensors = _repository.sensors().listen(
        (now) => setState(() => _sensor = now),
        onError: (Object _) {},
      );
    }
  }

  void _stop() {
    _timer?.cancel();
    _sensors?.cancel();
    _timer = null;
    _sensors = null;
  }

  Future<void> _read() async {
    if (_reading) return;
    _reading = true;
    try {
      switch (_tab) {
        case _Tab.cpu:
          _cpu = await _repository.cpuLive();
        case _Tab.memory:
          _memory = await _repository.memoryLive();
          _volumes = await _repository.volumes();
        case _Tab.battery:
          _battery = await _repository.batteryLive();
        case _Tab.display:
          _display = await _repository.displayLive();
        case _Tab.system:
          _uptime = await _repository.uptimeMs();
      }
    } on CleanerException {
      // Nilai lama tidak dipakai lagi; barisnya menulis bahwa HP menutupnya.
      switch (_tab) {
        case _Tab.cpu:
          _cpu = null;
        case _Tab.memory:
          _volumes = null;
        case _Tab.battery:
          _battery = null;
        case _Tab.display:
          _display = null;
        case _Tab.system:
          _uptime = null;
      }
    } finally {
      _reading = false;
    }
    if (mounted) setState(() {});
  }

  void _show(_Tab tab) {
    setState(() => _tab = tab);
    _reading = false;
    _start();
  }

  @override
  Widget build(BuildContext context) {
    final details = _details;
    return Scaffold(
      appBar: AppBar(title: const Text('Info HP')),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _tabs(),
            ),
            Expanded(
              child: details == null
                  ? Center(
                      child: _problem == null
                          ? const CircularProgressIndicator()
                          : Padding(
                              padding: const EdgeInsets.all(20),
                              child: Notice(text: _problem!),
                            ),
                    )
                  : ListView(
                      key: ValueKey(_tab),
                      padding: const EdgeInsets.fromLTRB(20, 22, 20, 32),
                      children: _content(details),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tabs() => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: Neon.line)),
    ),
    child: Row(
      children: [
        for (final tab in _Tab.values)
          Expanded(
            child: Semantics(
              button: true,
              selected: tab == _tab,
              child: InkWell(
                onTap: () => _show(tab),
                child: Container(
                  height: 48,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        width: 2.5,
                        color: tab == _tab ? Neon.cyan : Colors.transparent,
                      ),
                    ),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      tab.label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: tab == _tab ? Neon.text : Neon.textSoft,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  List<Widget> _content(DeviceDetails details) => switch (_tab) {
    _Tab.cpu => _cpuTab(details),
    _Tab.memory => _memoryTab(details),
    _Tab.battery => _batteryTab(details),
    _Tab.display => _displayTab(details),
    _Tab.system => _systemTab(details),
  };

  List<Widget> _head(String title, String detail) => [
    Text(
      title,
      style: const TextStyle(
        color: Neon.text,
        fontFamily: Neon.display,
        fontSize: 34,
        fontWeight: FontWeight.w700,
        height: 1.1,
      ),
    ),
    const SizedBox(height: 4),
    Text(detail, style: Theme.of(context).textTheme.bodyMedium),
    const SizedBox(height: 20),
  ];

  List<Widget> _cpuTab(DeviceDetails d) {
    final groups = coreGroups(d.cores);
    final live = _cpu;
    final count = '${d.cores.length} inti';
    return [
      ..._head(
        d.chipName ?? d.chipCode,
        [
          if (d.chipName != null)
            [?d.chipMaker, d.chipCode].join(' ')
          else
            ?d.chipMaker,
          if (d.chipNm != null) '${d.chipNm} nm',
          if (d.cores.isNotEmpty) count,
        ].join(', '),
      ),
      if (d.cores.isNotEmpty) ...[
        _CoreBars(cores: d.cores, groups: groups, khz: live?.khz),
        const SizedBox(height: 20),
      ],
      for (final group in groups)
        InfoLine(label: group.name, value: group.describe()),
      InfoLine(label: 'GPU', value: d.gpuName),
      InfoLine(label: 'Arsitektur', value: d.abi),
      InfoLine(
        label: 'Status panas',
        value: live == null ? null : thermalText(live.thermalStatus),
      ),
      InfoLine(
        label: 'Beban GPU',
        value: live?.gpuLoad == null ? null : '${live!.gpuLoad}%',
      ),
    ];
  }

  List<Widget> _memoryTab(DeviceDetails d) {
    final now = _memory;
    if (now == null) return const [];
    final internal = _volumes
        ?.where((v) => v.kind == VolumeKind.internal)
        .firstOrNull;
    final card = _volumes
        ?.where((v) => v.kind == VolumeKind.sdCard)
        .firstOrNull;
    final used = now.total - now.available;
    final swap = now.swapTotal;
    return [
      ..._head(
        '${gigabytes(now.available)} GB kosong',
        d.advertisedRam == null
            ? 'RAM yang terbaca ${gigabytes(now.total)} GB'
            : 'RAM ${ramText(d.advertisedRam!)}',
      ),
      _Bar(
        fraction: used / now.total,
        left: 'Terpakai ${gigabytes(used)} GB',
        right: 'Total ${gigabytes(now.total)} GB',
      ),
      InfoLine(
        label: 'RAM terpasang',
        value: d.advertisedRam == null ? null : ramText(d.advertisedRam!),
      ),
      InfoLine(
        label: 'RAM terbaca sistem',
        value: '${gigabytes(now.total)} GB',
      ),
      InfoLine(
        label: 'Batas RAM menipis',
        value: formatMegabytes(now.threshold),
      ),
      InfoLine(
        label: 'Memori tambahan (swap)',
        value: swap == null || now.swapFree == null
            ? null
            : swap == 0
            ? 'Tidak ada'
            : '${gigabytes(swap - now.swapFree!)} dari ${gigabytes(swap)} GB',
      ),
      InfoLine(
        label: 'Penyimpanan',
        value: internal == null ? null : formatBytes(internal.totalBytes),
      ),
      InfoLine(
        label: 'Penyimpanan kosong',
        value: internal == null ? null : formatBytes(internal.freeBytes),
      ),
      InfoLine(
        label: 'Kartu SD',
        value: _volumes == null
            ? null
            : card == null
            ? 'Tidak terpasang'
            : 'Terpasang, ${formatBytes(card.totalBytes)}',
      ),
    ];
  }

  List<Widget> _batteryTab(DeviceDetails d) {
    final now = _battery;
    if (now == null) return const [];
    final percent = now.percent;
    final amps = now.milliAmps;
    return [
      ..._head(
        percent == null ? 'Baterai' : '$percent%',
        now.charging
            ? 'Sedang diisi'
            : now.plugged
            ? 'Tersambung ke pengisi daya, tidak sedang diisi'
            : 'Dipakai, tidak sedang diisi',
      ),
      if (percent != null)
        _Bar(
          fraction: percent / 100,
          left: 'Terisi',
          right: d.batteryCapacityMah == null
              ? ''
              : '${d.batteryCapacityMah} mAh saat baru',
        ),
      InfoLine(
        label: 'Suhu',
        value: now.tenthsCelsius == null
            ? null
            : '${decimal(now.tenthsCelsius! / 10, 1)} °C',
      ),
      InfoLine(
        label: 'Tegangan',
        value: now.milliVolts == null
            ? null
            : '${decimal(now.milliVolts! / 1000, 2)} V',
      ),
      InfoLine(
        label: 'Arus',
        value: amps == null ? null : '${decimal(amps, 0)} mA',
      ),
      InfoLine(label: 'Status dari Android', value: healthText(now.health)),
      InfoLine(label: 'Jenis', value: now.technology),
      InfoLine(
        label: 'Jumlah siklus isi ulang',
        value: now.cycles == null ? null : '${now.cycles}',
      ),
    ];
  }

  List<Widget> _displayTab(DeviceDetails d) {
    final now = _display;
    final size = '${d.widthPx} × ${d.heightPx}';
    final cameras = d.cameras;
    String rate(double hz) => '${hz.round()}';
    return [
      ..._head(
        d.inches == null ? size : '${decimal(d.inches!, 2)} inci',
        d.inches == null
            ? 'Ukuran layarnya tidak dibuka oleh HP ini'
            : 'Diagonal, dihitung dari resolusi dan kerapatan',
      ),
      InfoLine(label: 'Resolusi', value: size),
      InfoLine(
        label: 'Kerapatan',
        value: d.densityPpi == null ? null : '${d.densityPpi!.round()} ppi',
      ),
      InfoLine(
        label: 'Kecepatan layar',
        value: now == null ? null : '${rate(now.refreshRate)} Hz',
      ),
      if (d.refreshRates.length > 1)
        InfoLine(
          label: 'Kecepatan yang didukung',
          value: '${d.refreshRates.map(rate).join(', ')} Hz',
        ),
      InfoLine(
        label: 'Kecerahan sekarang',
        value: now?.brightness == null
            ? null
            : '${now!.brightness} dari ${now.brightnessMax}',
      ),
      InfoLine(label: 'OpenGL ES', value: d.glVersion),
      InfoLine(
        label: 'Kamera belakang',
        value: cameras == null
            ? null
            : cameraText(cameras.where((c) => !c.front)),
      ),
      InfoLine(
        label: 'Kamera depan',
        value: cameras == null
            ? null
            : cameraText(cameras.where((c) => c.front)),
      ),
      const SizedBox(height: 12),
      Text(
        'Hanya kamera yang dilaporkan Android. Lensa tambahan bisa tidak '
        'tercantum.',
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    ];
  }

  List<Widget> _systemTab(DeviceDetails d) {
    final now = _sensor;
    String present(bool here) => here ? 'Ada' : 'Tidak ada';
    return [
      ..._head(
        d.marketName ?? '${d.maker} ${d.model}',
        ['Android ${d.androidVersion}', ?d.skin].join(', '),
      ),
      InfoLine(label: 'Nomor model', value: d.model),
      InfoLine(label: 'Patch keamanan', value: patchText(d.securityPatch)),
      InfoLine(
        label: 'Menyala sejak',
        value: _uptime == null ? null : uptimeText(_uptime!),
      ),
      InfoLine(
        label: 'Akses aplikasi',
        value: switch (d.route) {
          ShellPath.shizuku => 'Shizuku',
          ShellPath.adb => 'ADB bawaan',
          ShellPath.root => 'Root',
          null => 'Belum diatur',
        },
      ),
      InfoLine(
        label: 'Root',
        value: d.rootDetected ? 'Terdeteksi' : 'Tidak terdeteksi',
      ),
      InfoLine(
        label: 'Akselerometer',
        value: !d.accelerometer
            ? 'Tidak ada'
            : now?.x == null
            ? 'Membaca…'
            : [now!.x!, now.y!, now.z!].map((v) => decimal(v, 1)).join('  '),
      ),
      InfoLine(label: 'Giroskop', value: present(d.gyroscope)),
      InfoLine(label: 'Kompas', value: present(d.compass)),
      InfoLine(
        label: 'Sensor cahaya',
        value: !d.light
            ? 'Tidak ada'
            : now?.lux == null
            ? 'Membaca…'
            : '${decimal(now!.lux!, 0)} lux',
      ),
    ];
  }
}

/// Kecepatan tiap inti saat ini, dibanding inti tercepat di HP ini.
class _CoreBars extends StatelessWidget {
  const _CoreBars({required this.cores, required this.groups, this.khz});
  final List<CpuCoreInfo> cores;
  final List<CoreGroup> groups;
  final List<int?>? khz;

  static const _gap = 8.0;

  @override
  Widget build(BuildContext context) {
    final top = groups
        .map((g) => g.maxKhz ?? 0)
        .fold(0, (a, b) => a > b ? a : b);
    return Column(
      children: [
        Row(
          spacing: _gap,
          children: [
            for (final group in groups)
              for (final core in group.cores)
                Expanded(child: _bar(context, group, _speed(core), top)),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: _gap,
          children: [
            for (final group in groups)
              Expanded(
                flex: group.cores.length,
                child: Container(
                  padding: const EdgeInsets.only(top: 6),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(color: group.color, width: 2),
                    ),
                  ),
                  child: Text(
                    '${group.cores.length} ${group.name.toLowerCase()}',
                    style: const TextStyle(fontSize: 13, color: Neon.textSoft),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        const Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'Kecepatan sekarang dalam GHz. Tanda - berarti inti sedang mati '
            'atau tidak terbaca.',
            style: TextStyle(fontSize: 13, color: Neon.textSoft),
          ),
        ),
      ],
    );
  }

  int? _speed(CpuCoreInfo core) {
    final position = cores.indexOf(core);
    final now = khz;
    return now == null || position >= now.length ? null : now[position];
  }

  Widget _bar(BuildContext context, CoreGroup group, int? speed, int top) {
    final share = speed == null || top == 0 ? 0.0 : (speed / top).clamp(0, 1);
    return Column(
      children: [
        Container(
          height: 132,
          clipBehavior: Clip.antiAlias,
          alignment: Alignment.bottomCenter,
          decoration: BoxDecoration(
            color: Neon.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Neon.line),
          ),
          child: share == 0
              ? null
              : AnimatedFractionallySizedBox(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 350),
                  curve: Curves.easeOut,
                  heightFactor: share.toDouble(),
                  widthFactor: 1,
                  alignment: Alignment.bottomCenter,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: group.color.withValues(alpha: 0.3),
                      border: Border(
                        top: BorderSide(color: group.color, width: 3),
                      ),
                    ),
                  ),
                ),
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            speed == null ? '-' : decimal(speed / 1e6, 1),
            style: const TextStyle(
              color: Neon.text,
              fontFamily: Neon.display,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.fraction, required this.left, required this.right});
  final double fraction;
  final String left;
  final String right;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        children: [
          Container(
            height: 18,
            clipBehavior: Clip.antiAlias,
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: const Color(0xFF1A2236),
              borderRadius: BorderRadius.circular(6),
            ),
            child: FractionallySizedBox(
              widthFactor: fraction.clamp(0, 1),
              heightFactor: 1,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  color: Neon.cyan,
                  borderRadius: BorderRadius.horizontal(
                    right: Radius.circular(4),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(child: Text(left, style: style)),
              Flexible(
                child: Text(right, style: style, textAlign: TextAlign.right),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
