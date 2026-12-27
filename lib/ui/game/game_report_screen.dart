import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../../util/format.dart';
import '../device/device_text.dart';
import '../theme.dart';
import '../widgets.dart';
import 'fps_chart.dart';
import 'game_text.dart';

/// Sesi berikutnya yang diminta dari laporan.
typedef NextGame = ({bool withMode, bool resume});

/// Hasil terukur sesi terakhir. Ditutup dengan [NextGame] bila pengguna ingin
/// main lagi.
class GameReportScreen extends StatefulWidget {
  const GameReportScreen({
    required this.repository,
    required this.packageName,
    required this.label,
    this.stillRunning = false,
    super.key,
  });
  final CleanerRepository repository;
  final String packageName;
  final String label;

  /// Gamenya masih hidup, jadi bisa dilanjutkan.
  final bool stillRunning;

  @override
  State<GameReportScreen> createState() => _GameReportScreenState();
}

class _GameReportScreenState extends State<GameReportScreen> {
  late final _reports = widget.repository.gameReports(widget.packageName);

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Laporan main')),
    body: GameBody(
      child: FutureBuilder(
        future: _reports,
        builder: (context, found) {
          if (!found.hasData) {
            return Center(
              child: found.hasError
                  ? const Notice(text: 'Laporan tidak bisa dibaca')
                  : const CircularProgressIndicator(),
            );
          }
          final both = [?found.data!.withMode, ?found.data!.withoutMode]
            ..sort((a, b) => b.startedMs.compareTo(a.startedMs));
          if (both.isEmpty) {
            return const Center(child: Text('Belum ada laporan'));
          }
          return _content(
            context,
            both.first,
            both.length > 1 ? found.data! : null,
          );
        },
      ),
    ),
  );

  Widget _content(BuildContext context, GameReport now, GameReports? both) {
    final text = Theme.of(context).textTheme;
    final average = now.averageFps;
    final next = now.withMode
        ? 'Ukur tanpa Mode Gaming'
        : 'Main dengan Mode Gaming';
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            children: [
              Text(
                '${widget.label}, ${formatMoment(now.startedMs)}, '
                '${now.withMode ? 'dengan' : 'tanpa'} Mode Gaming',
                style: text.bodyMedium,
              ),
              const SizedBox(height: 10),
              if (average == null)
                Text('FPS tidak terbaca', style: text.headlineSmall)
              else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      '${average.round()}',
                      style: text.displayLarge?.copyWith(
                        fontSize: 60,
                        fontWeight: FontWeight.w700,
                        shadows: [
                          Shadow(
                            color: Neon.cyan.withValues(alpha: 0.45),
                            blurRadius: 22,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('FPS', style: text.headlineSmall),
                  ],
                ),
              const SizedBox(height: 4),
              Text(
                average == null
                    ? 'Selama ${playedText(now.playedMs)} tidak ada frame yang '
                          'bisa dihitung.'
                    : 'rata-rata selama ${playedText(now.playedMs)}',
                style: text.bodyMedium,
              ),
              if (now.interrupted) ...[
                const SizedBox(height: 12),
                const Notice(
                  text:
                      'Terputus: aplikasi ini mati di tengah permainan. Angka '
                      'berikut hanya sampai catatan terakhir.',
                ),
              ],
              const SizedBox(height: 22),
              if (average != null && now.lowestFps != null) ...[
                FpsChart(
                  fps: now.fps,
                  pointMs: now.pointMs,
                  playedMs: now.playedMs,
                  lowest: now.lowestFps!,
                ),
                const SizedBox(height: 16),
              ],
              InfoLine(label: 'Suhu baterai', value: _heat(now)),
              InfoLine(label: 'Baterai terpakai', value: _battery(now)),
              if (now.notifications != null)
                InfoLine(
                  label: 'Notifikasi masuk',
                  value: '${now.notifications}',
                ),
              if (now.withMode) ...[
                InfoLine(
                  label: 'Aplikasi ditutup',
                  value: now.closedApps == null
                      ? 'Tidak ada'
                      : '${now.closedApps}',
                ),
                InfoLine(
                  label: 'RAM kosong',
                  value: ramChange(now.ramBefore, now.ramAfter),
                ),
                InfoLine(
                  label: 'Mode game Android',
                  value: modeResultText(now.mode, now.scale),
                ),
              ],
              const Divider(color: Neon.line, height: 1),
              const SizedBox(height: 14),
              if (both == null) ...[
                Text('Belum ada pembanding', style: text.bodyLarge),
                const SizedBox(height: 2),
                Text(
                  now.withMode
                      ? 'Main sekali tanpa Mode Gaming agar terlihat apakah '
                            'mode ini benar membantu di game ini.'
                      : 'Main sekali dengan Mode Gaming agar terlihat apakah '
                            'mode ini benar membantu di game ini.',
                  style: text.bodyMedium,
                ),
              ] else
                ..._compare(text, both.withMode!, both.withoutMode!),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: !widget.stillRunning
              ? NeonButton(
                  label: next,
                  color: Neon.cyan,
                  onPressed: () => _leave(withMode: !now.withMode),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    NeonButton(
                      label: 'Lanjut main',
                      color: Neon.cyan,
                      onPressed: () =>
                          _leave(withMode: now.withMode, resume: true),
                    ),
                    const SizedBox(height: 4),
                    TextButton(
                      onPressed: () => _leave(withMode: !now.withMode),
                      child: Text(next),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  void _leave({required bool withMode, bool resume = false}) =>
      Navigator.of(context).pop<NextGame>((withMode: withMode, resume: resume));

  static String _heat(GameReport r) =>
      changeText(r.startTenthsCelsius, r.endTenthsCelsius, 10, 0, '°C');

  static String _battery(GameReport r) => r.batteryUsed == null
      ? 'Tidak dihitung, HP sempat diisi'
      : '${r.batteryUsed}%';

  static String _fps(double? value) =>
      value == null ? 'Tidak terbaca' : '${value.round()}';

  List<Widget> _compare(TextTheme text, GameReport on, GameReport off) {
    TableRow row(String name, String a, String b, {bool head = false}) {
      final style = head ? text.bodyMedium : text.bodyLarge;
      Widget cell(String value, {TextStyle? style, bool end = true}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Text(
          value,
          textAlign: end ? TextAlign.right : TextAlign.left,
          style: style,
        ),
      );
      return TableRow(
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Neon.line)),
        ),
        children: [
          cell(name, style: text.bodyMedium, end: false),
          cell(a, style: style),
          cell(b, style: style),
        ],
      );
    }

    String used(GameReport r) =>
        r.batteryUsed == null ? 'Sempat diisi' : '${r.batteryUsed}%';
    return [
      Text('Perbandingan', style: text.bodyLarge),
      const SizedBox(height: 6),
      Table(
        columnWidths: const {
          0: FlexColumnWidth(1.2),
          1: FlexColumnWidth(),
          2: FlexColumnWidth(),
        },
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          row('', 'Dengan mode', 'Tanpa mode', head: true),
          row('FPS rata-rata', _fps(on.averageFps), _fps(off.averageFps)),
          row('FPS terendah', _fps(on.lowestFps), _fps(off.lowestFps)),
          row('Lama main', playedText(on.playedMs), playedText(off.playedMs)),
          row('Suhu baterai', _heat(on), _heat(off)),
          row('Baterai terpakai', used(on), used(off)),
        ],
      ),
      const SizedBox(height: 10),
      Text(
        'Angkanya hanya sebanding bila adegan dan lama mainnya mirip.',
        style: text.bodyMedium,
      ),
    ];
  }
}
