/// Ukuran dalam satuan desimal, sama seperti halaman Penyimpanan di Android.
({String value, String unit}) splitBytes(int bytes) {
  final size = bytes < 0 ? 0 : bytes;
  if (size >= 1e9) {
    final gb = size / 1e9;
    return (value: _decimal(gb, gb < 10 ? 2 : (gb < 100 ? 1 : 0)), unit: 'GB');
  }
  if (size >= 1e6) {
    final mb = size / 1e6;
    return (value: _decimal(mb, mb < 10 ? 1 : 0), unit: 'MB');
  }
  return (value: _decimal(size / 1e3, 0), unit: 'KB');
}

String formatBytes(int bytes) {
  final parts = splitBytes(bytes);
  return '${parts.value} ${parts.unit}';
}

String _decimal(double value, int digits) =>
    value.toStringAsFixed(digits).replaceAll('.', ',');

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', //
  'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
];

String formatDay(int milliseconds) {
  final time = DateTime.fromMillisecondsSinceEpoch(milliseconds);
  return '${time.day} ${_months[time.month - 1]} ${time.year}';
}

String formatMoment(int milliseconds) {
  final time = DateTime.fromMillisecondsSinceEpoch(milliseconds);
  String two(int value) => value.toString().padLeft(2, '0');
  return '${formatDay(milliseconds)}, ${two(time.hour)}.${two(time.minute)}';
}

/// Dibulatkan ke MB dengan titik ribuan, untuk dicocokkan dengan angka Android.
String formatMegabytes(int bytes) {
  final digits = (bytes / 1e6).round().toString();
  return '${digits.replaceAllMapped(RegExp(r'(?<=\d)(?=(\d{3})+$)'), (_) => '.')} MB';
}

String formatSeconds(int milliseconds) => milliseconds < 100
    ? 'kurang dari 0,1 detik'
    : '${_decimal(milliseconds / 1000, 1)} detik';
