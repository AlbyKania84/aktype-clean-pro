// Membuat ikon neon dari logo asli Aktype Studio (tool/ikon_asli.png).
// Bentuknya tidak diubah, hanya warna dan cahayanya:
//   flutter test tool/buat_ikon.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

const _magenta = ui.Color(0xFFFF2D88);
const _violet = ui.Color(0xFFB246FF);
const _cyan = ui.Color(0xFF1FF2D5);
const _white = ui.Color(0xFFF3F7FF);
const _densities = {
  'mdpi': 108,
  'hdpi': 162,
  'xhdpi': 216,
  'xxhdpi': 324,
  'xxxhdpi': 432,
};

void main() {
  test('ikon', () async {
    final bytes = File('tool/ikon_asli.png').readAsBytesSync();
    final codec = await ui.instantiateImageCodec(bytes);
    final logo = (await codec.getNextFrame()).image;
    for (final MapEntry(:key, :value) in _densities.entries) {
      final folder = 'android/app/src/main/res/drawable-$key';
      Directory(folder).createSync(recursive: true);
      await _save('$folder/ic_launcher_foreground.png', value, (canvas) {
        _neon(canvas, logo);
      });
      await _save('$folder/ic_launcher_monochrome.png', value, (canvas) {
        _shape(canvas, logo, ui.Paint(), color: _white);
      });
    }
    await _save('build/layar/ikon.png', 432, (canvas) {
      canvas.drawColor(const ui.Color(0xFF04060C), ui.BlendMode.src);
      _neon(canvas, logo);
    });
  });
}

Future<void> _save(String path, int size, void Function(ui.Canvas) draw) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)..scale(size / 1024);
  draw(canvas);
  final image = await recorder.endRecording().toImage(size, size);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(data!.buffer.asUint8List());
}

/// Diperkecil sedikit agar seluruh logo masuk lingkaran aman ikon adaptif.
void _logo(ui.Canvas canvas, ui.Image logo, ui.Paint paint) {
  canvas
    ..save()
    ..translate(512, 512)
    ..scale(0.95)
    ..translate(-512, -511)
    ..drawImage(
      logo,
      ui.Offset.zero,
      paint..filterQuality = ui.FilterQuality.medium,
    )
    ..restore();
}

/// Siluet logo diisi satu warna atau gradasi magenta ke cyan.
void _shape(
  ui.Canvas canvas,
  ui.Image logo,
  ui.Paint layer, {
  ui.Color? color,
}) {
  const all = ui.Rect.fromLTWH(0, 0, 1024, 1024);
  canvas.saveLayer(all, layer);
  _logo(canvas, logo, ui.Paint());
  final fill = ui.Paint()..blendMode = ui.BlendMode.srcIn;
  if (color == null) {
    fill.shader = ui.Gradient.linear(
      const ui.Offset(310, 690),
      const ui.Offset(720, 330),
      [_magenta, _violet, _cyan],
      [0, 0.5, 1],
    );
  } else {
    fill.color = color;
  }
  canvas
    ..drawRect(all, fill)
    ..restore();
}

void _neon(ui.Canvas canvas, ui.Image logo) {
  for (final (blur, strength) in [(30.0, 0.55), (12.0, 0.6)]) {
    _shape(
      canvas,
      logo,
      ui.Paint()
        ..color = _white.withValues(alpha: strength)
        ..imageFilter = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
    );
  }
  _shape(canvas, logo, ui.Paint());
}
