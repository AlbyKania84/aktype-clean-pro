import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Tab sebaris yang mengecilkan namanya bila tidak muat.
class TabStrip extends StatelessWidget {
  const TabStrip({
    required this.labels,
    required this.selected,
    required this.onSelect,
    this.scrolls = false,
    super.key,
  });
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;

  /// Bisa digeser bila tidak muat, alih-alih mengecilkan namanya.
  final bool scrolls;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: Neon.line)),
    ),
    child: scrolls
        ? _ScrollingTabs(this)
        : Row(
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
                              color: i == selected
                                  ? Neon.cyan
                                  : Colors.transparent,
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

class _ScrollingTabs extends StatefulWidget {
  const _ScrollingTabs(this.strip);
  final TabStrip strip;

  @override
  State<_ScrollingTabs> createState() => _ScrollingTabsState();
}

class _ScrollingTabsState extends State<_ScrollingTabs> {
  late final _keys = [for (final _ in widget.strip.labels) GlobalKey()];

  @override
  void didUpdateWidget(_ScrollingTabs old) {
    super.didUpdateWidget(old);
    if (old.strip.selected == widget.strip.selected) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final tab = _keys[widget.strip.selected].currentContext;
      if (tab == null) return;
      Scrollable.ensureVisible(
        tab,
        alignment: 0.5,
        duration: MediaQuery.disableAnimationsOf(tab)
            ? Duration.zero
            : const Duration(milliseconds: 200),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final strip = widget.strip;
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: box.maxWidth),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final (i, label) in strip.labels.indexed)
                Semantics(
                  key: _keys[i],
                  button: true,
                  selected: i == strip.selected,
                  child: InkWell(
                    onTap: () => strip.onSelect(i),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            width: 2.5,
                            color: i == strip.selected
                                ? Neon.cyan
                                : Colors.transparent,
                          ),
                        ),
                      ),
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: i == strip.selected
                              ? Neon.text
                              : Neon.textSoft,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Halaman per tab yang bisa digeser ke kiri dan kanan.
class SwipeTabs extends StatefulWidget {
  const SwipeTabs({
    required this.labels,
    required this.onSelect,
    required this.page,
    this.scrolls = false,
    super.key,
  });
  final bool scrolls;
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
          scrolls: widget.scrolls,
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
