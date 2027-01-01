import 'package:aktype_clean_pro/ui/terminal/terminal_log.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  List<String> read(List<String> parts) {
    final block = TerminalLog().begin(1, 'x');
    for (final part in parts) {
      block.add(part, error: false);
    }
    return [for (final line in block.lines) line.text];
  }

  test('baris, tab, dan kemajuan yang ditimpa', () {
    expect(read(['a\nb\r\n\nc']), ['a', 'b', '', 'c']);
    expect(read(['10%\r20%\r', '100%\n']), ['100%']);
    expect(read(['a\tb']), ['a       b']);
    expect(read(['ab\x08c\x07']), ['ac']);
  });

  test('kode ANSI dibuang di potongan mana pun, warnanya dipakai', () {
    const text = '\x1b[1;31mgagal\x1b[0m oke\x1b[2J\x1b]0;judul\x07\x1b(B!\n';
    for (var cut = 0; cut <= text.length; cut++) {
      expect(read([text.substring(0, cut), text.substring(cut)]), [
        'gagal oke!',
      ]);
    }
    final block = TerminalLog().begin(1, 'x')
      ..add('$text\x1b[38;5;2mhijau\x1b[38;2;1;2;3mlain', error: false);
    final spans = block.lines.first.spans;
    expect(
      (spans.first.text, spans.first.color, spans.first.bold),
      ('gagal', 1, true),
    );
    expect(spans.last.color, isNull);
    expect(block.lines.last.spans.first.color, 2);
  });

  test('stdout dan stderr tidak saling memotong baris', () {
    final block = TerminalLog().begin(1, 'x')
      ..add('sete', error: false)
      ..add('salah\n', error: true)
      ..add('ngah\n', error: false);
    expect(
      [for (final l in block.lines) (l.text, l.error)],
      [('setengah', false), ('salah', true)],
    );
  });

  test('baris sangat panjang dipecah di layar tetapi utuh saat disalin', () {
    final long = '${'x' * 1999}😀${'y' * 3000}';
    final block = TerminalLog().begin(1, 'cat')
      ..add('$long\nz\n', error: false);
    expect(block.lines.length, 4);
    expect(block.total, 2);
    expect(block.copy, '\$ cat\n$long\nz');
  });

  test('yang terlama dibuang dan jumlahnya dicatat', () {
    final log = TerminalLog(maxLines: 100, maxChars: 1000);
    log.begin(1, 'a').add('satu\n', error: false);
    final block = log.begin(2, 'logcat');
    for (var i = 0; i < 500; i++) {
      block.add('$i\n', error: false);
      log.trim();
    }
    expect(log.blocks, [block]);
    expect((log.lines, block.total, block.dropped), (100, 500, 400));
    expect(block.lines.last.text, '499');
    block.add('${'x' * 5000}\n', error: false);
    log.trim();
    expect(log.chars, lessThanOrEqualTo(1000));
    expect(log.chars, block.lines.fold<int>(0, (sum, l) => sum + l.length));
  });

  test('mengosongkan tidak menghilangkan perintah yang berjalan', () {
    final log = TerminalLog();
    log.begin(1, 'a').refusal = 'tidak';
    final block = log.begin(2, 'logcat')..add('a\nb', error: false);
    log.clear();
    expect(log.blocks, [block]);
    expect((log.lines, log.chars), (0, 0));
    block.add('c\n', error: false);
    expect([for (final l in block.lines) l.text], ['c']);
    expect((log.lines, log.chars), (1, 1));
  });
}
