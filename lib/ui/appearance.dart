import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/cleaner_repository.dart';
import 'theme.dart';

/// Tema dan efek tekan yang dipilih. Hanya bisa membaca dan menyimpan pilihan
/// itu, jadi layar Tampilan tidak punya jalan ke pembersihan.
class Appearance extends ChangeNotifier {
  Appearance({required this._read, required this._save});

  Appearance.of(CleanerRepository repository)
    : this(read: repository.appearance, save: repository.saveAppearance);

  final Future<Look> Function() _read;
  final Future<void> Function(Look) _save;

  AppTheme _theme = AppTheme.dark;
  bool _amoledAtNight = false;
  HoldEffect _effect = HoldEffect.collapse;

  AppTheme get theme => _theme;
  bool get amoledAtNight => _amoledAtNight;
  HoldEffect get effect => _effect;

  /// Pilihan terakhir gagal disimpan, jadi hanya berlaku sampai aplikasi ditutup.
  bool unsaved = false;

  Future<void> load() async {
    try {
      final look = await _read();
      _theme = look.theme;
      _amoledAtNight = look.amoledAtNight;
      _effect = look.effect;
      notifyListeners();
    } on CleanerException {
      // Tetap memakai bawaan.
    }
  }

  void choose({AppTheme? theme, bool? amoledAtNight, HoldEffect? effect}) {
    _theme = theme ?? _theme;
    _amoledAtNight = amoledAtNight ?? _amoledAtNight;
    _effect = effect ?? _effect;
    notifyListeners();
    unawaited(_store());
  }

  Future<void> _store() async {
    var failed = false;
    try {
      await _save(
        Look(theme: _theme, amoledAtNight: _amoledAtNight, effect: _effect),
      );
    } on CleanerException {
      failed = true;
    }
    if (failed == unsaved) return;
    unsaved = failed;
    notifyListeners();
  }

  Palette palette(Brightness phone) => switch (_theme) {
    AppTheme.dark => Palette.dark,
    AppTheme.amoled => Palette.amoled,
    AppTheme.light => Palette.light,
    AppTheme.phone when phone == Brightness.light => Palette.light,
    AppTheme.phone => _amoledAtNight ? Palette.amoled : Palette.dark,
  };
}
