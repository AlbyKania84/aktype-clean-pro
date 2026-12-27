import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets.dart';

/// Kalimat untuk pengguna. Teks teknis setelah tab hanya tampil di balik Detail.
class ProblemNotice extends StatefulWidget {
  const ProblemNotice(this.problem, {super.key});
  final String problem;

  @override
  State<ProblemNotice> createState() => _ProblemNoticeState();
}

class _ProblemNoticeState extends State<ProblemNotice> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final rows = [
      for (final line in widget.problem.split('\n')) line.split('\t'),
    ];
    final detail = [
      for (final row in rows)
        if (row.length > 1) row.skip(1).join(' '),
    ].join('\n');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Notice(
          text: rows.map((row) => row.first).join('\n'),
          action: detail.isEmpty ? null : 'Detail',
          onTap: detail.isEmpty ? null : () => setState(() => _open = !_open),
        ),
        if (_open && detail.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
            child: SelectableText(
              detail,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: Neon.textSoft),
            ),
          ),
      ],
    );
  }
}
