import 'package:aktype_clean_pro/data/cleaner_repository.dart';
import 'package:aktype_clean_pro/ui/cleaner_view_model.dart';
import 'package:aktype_clean_pro/util/format.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_repository.dart';

Iterable<JunkFile> ofKind(CleanerViewModel model, JunkKind kind) =>
    model.scan!.files.where((file) => file.kind == kind);

void main() {
  Future<CleanerViewModel> started(FakeRepository repository) async {
    final model = CleanerViewModel(repository);
    await model.start();
    return model;
  }

  test('ukuran memakai satuan desimal dan koma', () {
    expect(formatBytes(3240000000), '3,24 GB');
    expect(formatBytes(11200000000), '11,2 GB');
    expect(formatBytes(88000000), '88 MB');
    expect(formatBytes(4200000), '4,2 MB');
    expect(formatBytes(-5), '0 KB');
    expect(formatMegabytes(18514300000), '18.514 MB');
    expect(formatMegabytes(950000000), '950 MB');
  });

  test('file sisa tidak pernah terpilih dengan sendirinya', () async {
    final model = await started(FakeRepository(reviewed: true));
    expect(model.selectedPaths, isEmpty);
    expect(model.selectedBytes, model.cacheBytes);
    expect(model.totalBytes, greaterThan(model.selectedBytes));
    await model.clean();
    expect(model.result, isNotNull);
    expect(model.stage, Stage.working, reason: 'Hasil menunggu animasi');
  });

  test('pembersihan pertama wajib lewat Rincian', () async {
    final repository = FakeRepository();
    final model = await started(repository);
    expect(model.gate, CleanGate.needsReview);
    expect(await model.clean(), isFalse);
    expect(repository.lastRequest, isNull);
    await model.approveReview();
    expect(repository.reviewed, isTrue);
    expect(model.gate, CleanGate.ready);
  });

  test('hanya path yang dicentang yang dikirim untuk dihapus', () async {
    final repository = FakeRepository(reviewed: true);
    final model = await started(repository);
    model
      ..setIncludeCache(false)
      ..toggleFiles(ofKind(model, JunkKind.apk), true)
      ..toggleFiles(
        ofKind(model, JunkKind.apk).where((f) => f.name == 'game.apk'),
        false,
      );
    await model.clean();
    expect(repository.lastRequest!.clearCache, isFalse);
    expect(repository.lastRequest!.paths, [
      '$root/Download/Browser/editor.apk',
    ]);
    expect(model.selectedPaths, isEmpty);
  });

  test('cache dan folder sisa butuh Shizuku, file biasa tidak', () async {
    final model = await started(FakeRepository(reviewed: true, shizuku: false));
    expect(model.gate, CleanGate.needsPath);
    model
      ..setIncludeCache(false)
      ..toggleFiles(ofKind(model, JunkKind.apk), true);
    expect(model.gate, CleanGate.ready);
    model.toggleFiles(ofKind(model, JunkKind.orphan), true);
    expect(model.gate, CleanGate.needsPath);
  });

  test('pilihan yang hilang dari hasil pindai baru ikut dilepas', () async {
    final repository = FakeRepository(reviewed: true);
    final model = await started(repository);
    model.toggleFiles(ofKind(model, JunkKind.apk), true);
    repository.nextScan = sampleScan(withFiles: false);
    await model.rescan();
    expect(model.selectedPaths, isEmpty);
  });

  test('Pindai dulu tidak menghapus dan kembali ke Beranda', () async {
    final repository = FakeRepository(reviewed: true);
    final model = await started(repository);
    final scan = model.scanForReview();
    expect(model.stage, Stage.scanning);
    expect(await model.clean(), isFalse);
    expect(await scan, isTrue);
    expect(model.stage, Stage.home);
    expect(repository.scans, 2);
    expect(repository.lastRequest, isNull);
    expect(model.selectedPaths, isEmpty);
  });

  test('gagal atau nol tidak pernah dihitung berhasil', () async {
    Future<bool> succeeded(FakeRepository repository) async {
      final model = await started(repository);
      await model.clean();
      return model.succeeded;
    }

    FakeRepository ready() => FakeRepository(reviewed: true);
    expect(await succeeded(ready()), isTrue);
    expect(await succeeded(ready()..freed = 0), isFalse);
    expect(await succeeded(ready()..freed = -4000), isFalse);
    expect(await succeeded(ready()..cacheError = 'putus'), isFalse);
  });

  test('hasil terakhir dibaca kembali saat aplikasi dibuka', () async {
    final repository = FakeRepository(reviewed: true);
    final model = await started(repository);
    expect(model.lastResult, isNull);
    await model.clean();
    expect(model.lastResult, same(model.result));
    expect((await started(repository)).lastResult, isNotNull);
  });

  test('kegagalan mengembalikan ke Beranda dengan pesan', () async {
    final repository = FakeRepository(reviewed: true)
      ..cleanError = const CleanerException('Shizuku terputus');
    final model = await started(repository);
    expect(await model.clean(), isFalse);
    expect(model.stage, Stage.home);
    expect(model.error, 'Shizuku terputus');
  });

  test('izin yang baru aktif memicu pindai ulang sekali', () async {
    final repository = FakeRepository(reviewed: true, shizuku: false);
    final model = await started(repository);
    await model.refreshPermissions();
    expect(repository.scans, 1);
    await model.requestShizuku();
    expect(repository.scans, 2);
  });
}
