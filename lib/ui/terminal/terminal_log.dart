import 'dart:collection';

import '../../data/cleaner_repository.dart';

/// Potongan teks dengan gaya yang sama. [color] nomor warna ANSI 0 sampai 15.
class TermSpan {
  TermSpan(this.text, this.color, this.bold);
  String text;
  final int? color;
  final bool bold;
}

class TermLine {
  TermLine({required this.error, this.joined = false});
  final bool error;

  /// Sambungan dari baris di atasnya yang terlalu panjang, bukan baris baru.
  final bool joined;
  final spans = <TermSpan>[];
  int length = 0;

  String get text => spans.map((span) => span.text).join();
}

/// Satu perintah beserta keluarannya.
class TerminalBlock {
  TerminalBlock(this.id, this.command, this._log);
  final int id;
  final String command;
  final TerminalLog _log;
  final lines = ListQueue<TermLine>();

  /// Semua baris yang pernah keluar, termasuk [dropped] yang sudah dibuang.
  int total = 0;
  int dropped = 0;
  bool connecting = true;
  DateTime? started;
  TerminalEnd? end;

  /// Alasan perintahnya tidak dijalankan.
  String? refusal;

  /// [refusal] soal jalur, jadi diberi tombol ke halaman Izin.
  bool routeProblem = false;

  /// Catatan aplikasi, misalnya sambungan yang mulai dari awal.
  String? note;

  late final _out = _Reader(this, error: false);
  late final _err = _Reader(this, error: true);

  bool get running => end == null && refusal == null;

  void add(String text, {required bool error}) =>
      (error ? _err : _out).feed(text);

  String get copy {
    final result = StringBuffer('\$ $command');
    for (final line in lines) {
      if (!line.joined) result.write('\n');
      result.write(line.text);
    }
    if (refusal case final refusal?) result.write('\n$refusal');
    return '$result';
  }
}

/// Yang tampil di layar, dengan batas supaya logcat tidak memenuhi memori.
class TerminalLog {
  TerminalLog({this.maxLines = 5000, this.maxChars = 1000000});
  final int maxLines;
  final int maxChars;
  static const maxBlocks = 200;
  static const maxLineLength = 2000;

  final blocks = <TerminalBlock>[];
  int _lines = 0;
  int _chars = 0;
  int get lines => _lines;
  int get chars => _chars;

  TerminalBlock begin(int id, String command) {
    final block = TerminalBlock(id, command, this);
    blocks.add(block);
    trim();
    return block;
  }

  /// Membuang yang terlama dulu.
  void trim() {
    while (blocks.length > maxBlocks) {
      _remove(blocks.first);
    }
    while (_lines > maxLines || _chars > maxChars) {
      final block = blocks.firstWhere((block) => block.lines.isNotEmpty);
      if (block != blocks.first) {
        _remove(blocks.first);
        continue;
      }
      final line = block.lines.removeFirst();
      _lines--;
      _chars -= line.length;
      block.dropped++;
      if (block.lines.isEmpty && block != blocks.last) _remove(block);
    }
  }

  void _remove(TerminalBlock block) {
    for (final line in block.lines) {
      _lines--;
      _chars -= line.length;
    }
    blocks.remove(block);
  }

  /// Perintah yang masih berjalan tetap ada, hanya keluarannya yang dikosongkan.
  void clear() {
    final running = blocks.where((block) => block.running).toList();
    for (final block in [...blocks]) {
      _remove(block);
    }
    for (final block in running) {
      block
        ..dropped += block.lines.length
        ..lines.clear()
        .._out.forget()
        .._err.forget();
      blocks.add(block);
    }
  }

  String get copy => blocks.map((block) => block.copy).join('\n\n');
}

/// Mengubah aliran teks terminal menjadi baris. Warna ANSI dipakai, perintah
/// kursor dan kode lain dibuang.
class _Reader {
  _Reader(this._block, {required this.error});
  final TerminalBlock _block;
  final bool error;

  static final _control = RegExp('[\x00-\x1f\x7f]');
  static final _escape = RegExp(
    '\x1b(?:\\[([0-9;:?<=>]*)[ -/]*([@-~])'
    '|\\][^\x07\x1b]*(?:\x07|\x1b\\\\)'
    '|[PX^_][^\x1b]*\x1b\\\\'
    '|[ -/]+[0-~]'
    '|[0-OQ-WYZ\\\\`-~])',
  );

  TermLine? _open;
  String _pending = '';
  bool _rewind = false;
  int? _color;
  bool _bold = false;

  void forget() => _open = null;

  void feed(String added) {
    final text = _pending + added;
    _pending = '';
    var at = 0;
    while (at < text.length) {
      final next = text.indexOf(_control, at);
      if (next < 0) {
        _write(text.substring(at));
        break;
      }
      if (next > at) _write(text.substring(at, next));
      at = next + 1;
      switch (text.codeUnitAt(next)) {
        case 0x0a:
          _newLine();
        case 0x0d:
          _rewind = true;
        case 0x08:
          _backspace();
        case 0x09:
          _write(' ' * (8 - (_open?.length ?? 0) % 8));
        case 0x1b:
          final code = _escape.matchAsPrefix(text, next);
          if (code != null) {
            if (code.group(2) == 'm') _style(code.group(1)!);
            at = code.end;
          } else if (text.length - next < 256) {
            // Mungkin terpotong di antara dua kiriman.
            _pending = text.substring(next);
            return;
          }
      }
    }
  }

  TermLine _start({bool joined = false}) {
    final line = TermLine(error: error, joined: joined);
    _block.lines.add(line);
    if (!joined) _block.total++;
    _block._log._lines++;
    return _open = line;
  }

  void _newLine() {
    if (_open == null) _start();
    _open = null;
    _rewind = false;
  }

  void _write(String text) {
    var line = _open ?? _start();
    if (_rewind) {
      // Baris kemajuan seperti "10%\r20%" ditimpa, bukan ditumpuk.
      _rewind = false;
      _block._log._chars -= line.length;
      line
        ..spans.clear()
        ..length = 0;
    }
    var at = 0;
    while (at < text.length) {
      var room = TerminalLog.maxLineLength - line.length;
      if (room <= 0) {
        line = _start(joined: true);
        room = TerminalLog.maxLineLength;
      }
      var end = at + room;
      if (end >= text.length) {
        end = text.length;
      } else if (text.codeUnitAt(end) & 0xfc00 == 0xdc00) {
        end++; // Emoji tidak dibelah dua.
      }
      final part = text.substring(at, end);
      final last = line.spans.lastOrNull;
      if (last != null && last.color == _color && last.bold == _bold) {
        last.text += part;
      } else {
        line.spans.add(TermSpan(part, _color, _bold));
      }
      line.length += part.length;
      _block._log._chars += part.length;
      at = end;
    }
  }

  void _backspace() {
    final line = _open;
    final last = line?.spans.lastOrNull;
    if (line == null || last == null || last.text.isEmpty) return;
    last.text = last.text.substring(0, last.text.length - 1);
    if (last.text.isEmpty) line.spans.removeLast();
    line.length--;
    _block._log._chars--;
  }

  void _style(String codes) {
    final parts = codes
        .split(RegExp('[;:]'))
        .map((code) => int.tryParse(code) ?? 0)
        .toList();
    for (var i = 0; i < parts.length; i++) {
      switch (parts[i]) {
        case 0:
          _color = null;
          _bold = false;
        case 1:
          _bold = true;
        case 22:
          _bold = false;
        case 39:
          _color = null;
        case >= 30 && <= 37:
          _color = parts[i] - 30;
        case >= 90 && <= 97:
          _color = parts[i] - 90 + 8;
        case 38 || 48:
          final front = parts[i] == 38;
          final kind = i + 1 < parts.length ? parts[i + 1] : 0;
          if (kind == 5 && i + 2 < parts.length && front) {
            _color = parts[i + 2] < 16 ? parts[i + 2] : null;
          }
          i += kind == 5 ? 2 : 4;
      }
    }
  }
}
