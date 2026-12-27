import 'dart:math';

import '../../data/cleaner_repository.dart';

/// Batas bawah dan atas grafik arus, selalu memuat garis nol.
(int, int) chartRange(Iterable<int> values) {
  final low = values.fold(0, min);
  final high = values.fold(0, max);
  final step = switch (max(high, -low)) {
    <= 400 => 100,
    <= 2000 => 500,
    <= 5000 => 1000,
    _ => 2000,
  };
  int up(int value) => (value / step).ceil() * step;
  return (-up(-low), high == 0 && low == 0 ? step : up(high));
}

/// Null berarti sumbernya tidak disebut Android walau tersambung.
String? sourceText(BatteryLive now) => switch (now.source) {
  PowerSource.ac => 'Pengisi daya (AC)',
  PowerSource.usb => 'USB',
  PowerSource.wireless => 'Nirkabel',
  PowerSource.dock => 'Dok',
  null => now.plugged ? null : 'Baterai',
};

String stateText(BatteryLive now) => now.charging
    ? 'Sedang diisi'
    : !now.plugged
    ? 'Dipakai'
    : now.percent == 100
    ? 'Penuh'
    : 'Tersambung, tidak sedang diisi';

String methodText(ChargeMethod method) => switch (method) {
  ChargeMethod.counter => 'Dari penghitung muatan HP',
  ChargeMethod.current => 'Dari jumlah arus',
};
