import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/hold_painter.dart';
import '../theme.dart';

/// Inti yang harus ditahan dua detik penuh. Melepas, menggeser, atau menggulir
/// sebelum itu membatalkannya.
class HoldCore extends StatefulWidget {
  const HoldCore({
    required this.radius,
    required this.enabled,
    required this.blocked,
    required this.plain,
    required this.onProgress,
    required this.onHeld,
    required this.builder,
    this.onConfirm,
    this.onRescan,
    this.label = 'Bersihkan',
    this.purpose = 'membersihkan',
    super.key,
  });

  final double radius;

  /// Hanya di Beranda. Di layar lain Inti tidak menerima sentuhan.
  final bool enabled;

  /// Alasan belum bisa membersihkan, atau null.
  final String? Function() blocked;

  /// Menggambar cincin polos, bukan efek.
  final bool plain;
  final ValueChanged<double> onProgress;
  final VoidCallback onHeld;

  /// Nama tombolnya untuk pembaca layar, dan kelanjutan "Tahan untuk ...".
  final String label;
  final String purpose;

  /// Pembaca layar dan papan ketik tidak bisa menahan, jadi ditanya dulu.
  /// Tanpa ini efeknya berjalan sendiri sampai penuh.
  final VoidCallback? onConfirm;
  final VoidCallback? onRescan;

  /// Menerima petunjuk yang sedang tampil dan apakah itu jawaban atas ketukan.
  final Widget Function(BuildContext context, String hint, bool asked) builder;

  static const time = Duration(seconds: 2);

  @override
  State<HoldCore> createState() => _HoldCoreState();
}

class _HoldCoreState extends State<HoldCore>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _hold =
      AnimationController(
          vsync: this,
          duration: HoldCore.time,
          reverseDuration: const Duration(milliseconds: 500),
          // Tetap dua detik walau animasi Android dimatikan.
          animationBehavior: AnimationBehavior.preserve,
        )
        ..addListener(() => widget.onProgress(_hold.value))
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) _held();
          if (mounted) setState(() {});
        });
  Timer? _hiding;
  String? _answer;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _hiding?.cancel();
    _hold.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(HoldCore old) {
    super.didUpdateWidget(old);
    if (!widget.enabled || widget.blocked() != null) _cancel();
    if (!widget.enabled) _hide();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _cancel();
  }

  void _start(TapDownDetails _) {
    if (widget.blocked() != null) return;
    _hide();
    HapticFeedback.lightImpact();
    _hold.forward();
  }

  void _cancel() {
    if (_hold.status == AnimationStatus.forward) _hold.reverse();
  }

  void _release(TapUpDetails _) {
    final blocked = widget.blocked();
    // Setelah penuh, jari yang baru dilepas bukan ketukan.
    if (blocked == null && _hold.status != AnimationStatus.forward) return;
    _cancel();
    _say(blocked ?? 'Tahan 2 detik untuk ${widget.purpose}');
  }

  void _held() {
    HapticFeedback.heavyImpact();
    widget.onHeld();
    _hold.value = 0;
  }

  void _activate() {
    final blocked = widget.blocked();
    if (blocked != null) return _say(blocked);
    final confirm = widget.onConfirm;
    confirm == null ? _hold.forward() : confirm();
  }

  void _say(String text) {
    _hiding?.cancel();
    _hiding = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _answer = null);
    });
    setState(() => _answer = text);
  }

  void _hide() {
    _hiding?.cancel();
    _answer = null;
  }

  @override
  Widget build(BuildContext context) {
    final answer = _answer;
    final label = widget.builder(
      context,
      answer ??
          (widget.blocked() == null && _hold.isDismissed
              ? 'Tahan untuk ${widget.purpose}'
              : ''),
      answer != null,
    );
    if (!widget.enabled) return Center(child: label);
    final reach = widget.radius * 2.2;
    return CustomPaint(
      foregroundPainter: widget.plain
          ? HoldPainter(hold: _hold, radius: widget.radius)
          : null,
      child: Center(
        child: OverflowBox(
          maxWidth: reach,
          maxHeight: reach,
          child: SizedBox.square(
            dimension: reach,
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              button: true,
              label: widget.label,
              onTapHint: widget.onConfirm == null
                  ? 'memutar efeknya'
                  : 'membuka konfirmasi',
              onTap: _activate,
              customSemanticsActions: {
                const CustomSemanticsAction(label: 'Pindai ulang'):
                    ?widget.onRescan,
              },
              child: FocusableActionDetector(
                onShowFocusHighlight: (on) => setState(() => _focused = on),
                actions: {
                  ActivateIntent: CallbackAction<ActivateIntent>(
                    onInvoke: (_) => _activate(),
                  ),
                },
                child: ClipOval(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTapDown: _start,
                    onTapUp: _release,
                    onTapCancel: _cancel,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: _focused
                            ? Border.all(color: Neon.text, width: 2)
                            : null,
                      ),
                      child: Center(child: label),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
