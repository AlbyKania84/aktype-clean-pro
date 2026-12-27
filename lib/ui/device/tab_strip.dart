import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Tab sebaris yang mengecilkan namanya bila tidak muat.
class TabStrip extends StatelessWidget {
  const TabStrip({
    required this.labels,
    required this.selected,
    required this.onSelect,
    super.key,
  });
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: Neon.line)),
    ),
    child: Row(
      children: [
        for (final (i, label) in labels.indexed)
          Expanded(
            child: Semantics(
              button: true,
              selected: i == selected,
              child: InkWell(
                onTap: () => onSelect(i),
                child: Container(
                  height: 48,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        width: 2.5,
                        color: i == selected ? Neon.cyan : Colors.transparent,
                      ),
                    ),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: i == selected ? Neon.text : Neon.textSoft,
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
}

/// Halaman per tab yang bisa digeser ke kiri dan kanan.
class SwipeTabs extends StatefulWidget {
  const SwipeTabs({
    required this.labels,
    required this.onSelect,
    required this.page,
    super.key,
  });
  final List<String> labels;
  final ValueChanged<int> onSelect;
  final IndexedWidgetBuilder page;

  @override
  State<SwipeTabs> createState() => _SwipeTabsState();
}

class _SwipeTabsState extends State<SwipeTabs> {
  final _pages = PageController();
  int _selected = 0;

  /// Tab yang hanya dilewati saat menuju tab yang diketuk tidak ikut dibaca.
  int _travels = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _select(int index) {
    if (index == _selected) return;
    setState(() => _selected = index);
    widget.onSelect(index);
  }

  Future<void> _tap(int index) async {
    if (index == _selected) return;
    _select(index);
    if (MediaQuery.disableAnimationsOf(context)) {
      return _pages.jumpToPage(index);
    }
    final travel = ++_travels;
    await _pages.animateToPage(
      index,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
    if (!mounted || travel != _travels) return;
    _travels = 0;
    // Jari bisa menahan halamannya di tengah jalan.
    _select(_pages.page!.round());
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: TabStrip(
          labels: widget.labels,
          selected: _selected,
          onSelect: (index) => unawaited(_tap(index)),
        ),
      ),
      Expanded(
        child: PageView.builder(
          controller: _pages,
          itemCount: widget.labels.length,
          onPageChanged: (index) {
            if (_travels == 0) _select(index);
          },
          itemBuilder: widget.page,
        ),
      ),
    ],
  );
}
