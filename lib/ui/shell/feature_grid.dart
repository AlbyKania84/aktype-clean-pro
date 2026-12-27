import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

class Feature {
  const Feature({
    required this.icon,
    required this.color,
    required this.title,
    required this.detail,
    required this.onTap,
    this.locked = false,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String detail;
  final VoidCallback? onTap;

  /// Bisa dibuka untuk melihat, tetapi menghapusnya perlu mode Lengkap.
  final bool locked;
}

/// Semua fitur dalam kotak berikon. Jumlah kolom mengikuti lebar dan ukuran teks.
class FeatureGrid extends StatelessWidget {
  const FeatureGrid({required this.features, super.key});
  final List<Feature> features;

  static const _gap = 12.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final columns = (box.maxWidth / (130 * scale)).floor().clamp(
        1,
        box.maxWidth >= 520 ? 3 : 2,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: _gap,
        children: [
          for (var i = 0; i < features.length; i += columns)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: _gap,
                children: [
                  // Kotak terakhir yang sendirian mengisi seluruh baris.
                  for (final feature in features.sublist(
                    i,
                    math.min(i + columns, features.length),
                  ))
                    Expanded(child: _Tile(feature)),
                ],
              ),
            ),
        ],
      );
    },
  );
}

class _Tile extends StatelessWidget {
  const _Tile(this.feature);
  final Feature feature;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final enabled = feature.onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      child: Material(
        color: Neon.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Neon.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: feature.onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Icon(
                      feature.icon,
                      size: 28,
                      color: enabled ? feature.color : Neon.textSoft,
                    ),
                    if (feature.locked)
                      const Tooltip(
                        message: 'Menghapus perlu mode Lengkap',
                        child: Icon(
                          Icons.lock_outline,
                          size: 18,
                          color: Neon.textSoft,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(feature.title, style: text.bodyLarge),
                const SizedBox(height: 2),
                Text(feature.detail, style: text.bodyMedium),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
