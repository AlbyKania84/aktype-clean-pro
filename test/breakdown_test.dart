import 'package:aktype_clean_pro/data/cleaner_repository.dart';
import 'package:aktype_clean_pro/ui/breakdown.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_repository.dart';

JunkFile _file(String path, int bytes, {JunkKind kind = JunkKind.apk}) =>
    JunkFile(
      path: '$root/$path',
      name: path.split('/').last,
      bytes: bytes,
      kind: kind,
      modifiedMs: 1,
    );

AppChange _app(
  String label,
  int before,
  int after, {
  List<FolderChange> folders = const [],
}) => AppChange(
  packageName: label,
  label: label,
  beforeBytes: before,
  afterBytes: after,
  internalBefore: before,
  internalAfter: after,
  folders: folders,
);

CleanResult _result(List<AppChange> apps, [List<KindChange> kinds = const []]) {
  final storage = StorageInfo(totalBytes: 128 * gb, freeBytes: gb);
  return CleanResult(
    before: storage,
    after: storage,
    deletedCount: 0,
    failed: [],
    finishedAtMs: 0,
    apps: apps,
    kinds: kinds,
  );
}

void main() {
  const mb = 1000 * 1000;

  test('file dikelompokkan per folder, terbesar lebih dulu', () {
    final groups = groupByFolder([
      _file('Download/a.apk', 10),
      _file('Download/Lain/b.apk', 50),
      _file('Download/c.apk', 30),
    ]);
    expect(groups.map((g) => shortPath(g.path)), ['Download/Lain', 'Download']);
    expect(groups.map((g) => g.bytes), [50, 40]);
    expect(groups.last.files.map((f) => f.name), ['c.apk', 'a.apk']);
  });

  test('folder aplikasi terhapus berdiri sendiri', () {
    final groups = groupByFolder([
      _file('Android/data/x', 10, kind: JunkKind.orphan),
      _file('Android/data/y', 20, kind: JunkKind.orphan),
    ]);
    expect(groups.map((g) => folderTitle(g.path)), ['y', 'x']);
  });

  test('folder kosong di hasil tidak mengaku menambah ruang', () {
    final change = changesOf(
      _result([], [
        KindChange(
          kind: JunkKind.emptyFolder,
          beforeBytes: 0,
          afterBytes: 0,
          folders: [
            FolderChange(
              path: root,
              beforeBytes: 0,
              afterBytes: 0,
              beforeFiles: 5,
              afterFiles: 2,
            ),
          ],
        ),
      ]),
    ).single;
    expect(change.title, 'Folder kosong');
    expect(change.outcome, '3 dihapus');
    expect(change.children.single.title, 'Memori internal');
  });

  test('perubahan diurutkan menurut yang dibebaskan', () {
    final changes = changesOf(
      _result(
        [_app('A', 90 * mb, 80 * mb), _app('B', 50 * mb, 0)],
        [
          KindChange(
            kind: JunkKind.apk,
            beforeBytes: 30 * mb,
            afterBytes: 0,
            folders: [
              FolderChange(
                path: '$root/Download',
                beforeBytes: 30 * mb,
                afterBytes: 0,
                beforeFiles: 2,
                afterFiles: 0,
              ),
            ],
          ),
        ],
      ),
    );
    expect(changes.map((c) => c.title), ['B', 'Sisa pemasangan (APK)', 'A']);
    expect(changes.map((c) => c.freed), [50 * mb, 30 * mb, 10 * mb]);
    expect(changes[1].children.single.title, 'Download');
    expect(changes[1].children.single.detail, '2 file, tersisa 0');
    expect(freedByItems(changes), 90 * mb);
  });

  test('cache yang bertambah tidak dihitung sebagai dibebaskan', () {
    final change = changesOf(_result([_app('A', 5 * mb, 9 * mb)])).single;
    expect(change.freed, 0);
    expect(change.largest, 9 * mb);
  });

  test('aplikasi kecil digabung tanpa kehilangan jumlah', () {
    final changes = changesOf(
      _result([_app('A', 5 * mb, 0), _app('B', 400, 100), _app('C', 600, 0)]),
    );
    expect(changes.last.title, '2 lainnya di bawah 1 MB');
    expect((changes.last.before, changes.last.after), (1000, 100));
    expect(freedByItems(changes), 5 * mb + 900);
  });

  test('selisih kecil dengan ruang kosong tidak dipersoalkan', () {
    expect(totalsDiffer(1000 * mb, 990 * mb), isFalse);
    expect(totalsDiffer(1000 * mb, 900 * mb), isTrue);
    expect(totalsDiffer(2 * mb, 1500 * 1000), isFalse);
  });
}
