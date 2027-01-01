# Aktype Clean Pro

Pembersih cache dan file sisa untuk HP pribadi (Android 11 ke atas). Cache semua
aplikasi dihapus sekali tekan lewat Shizuku, ADB bawaan, atau root. Ada juga Manajer
aplikasi untuk menghapus dan memulihkan aplikasi bawaan, Info HP yang menampilkan keadaan HP
yang terukur, Info baterai, Mode Gaming, Izin aplikasi, Kunci aplikasi, Aplikasi berjalan, dan Terminal ADB. Tidak untuk Play Store.

APK ada di [halaman rilis](https://github.com/AlbyKania84/aktype-clean-pro/releases). Pilih
`arm64-v8a` untuk kebanyakan HP sekarang, dan pasang di atas versi lama tanpa mencopotnya.

**Baca dulu sebelum menghapus:**

- Mode bawaan hanya menghapus cache. Mode Lengkap membuka penghapusan file dan aplikasi, dan
  sebagian besar file yang dihapus di sana tidak bisa dikembalikan.
- Menghapus aplikasi bawaan bisa membuat HP bermasalah atau gagal menyala. Datanya tidak
  kembali walau aplikasinya dipulihkan. Cadangkan data penting dulu.

## Menjalankan

```
flutter run --release
flutter test
flutter build apk
```

Tes aturan file aman (Kotlin), dari folder `android`, butuh `JAVA_HOME` dan `ANDROID_HOME`:

```
./gradlew :app:testDebugUnitTest
```

Setelah mengganti logo di `tool/ikon_asli.png`, buat ulang ikonnya:

```
flutter test tool/buat_ikon.dart
```

Setelah mengubah `pigeons/cleaner_api.dart`:

```
dart run pigeon --input pigeons/cleaner_api.dart
```

Hasilnya ada di `build/app/outputs/flutter-apk/app-release.apk`.

## Kunci tanda tangan

Kunci tanda tangan tidak ada di repo ini dan harus dicadangkan sendiri. APK dari kunci lain
tidak bisa dipasang sebagai pembaruan; aplikasi lama harus dicopot dulu, dan izinnya hilang.
Build rilis memakai kunci debug Android di PC yang membangunnya.

## Status pengujian

Versi 1.16.0 (Terminal ADB) belum diuji di emulator atau HP. Pemeriksaan perintah berisiko, pemisahan hasil, penghentian seluruh keluarga proses, batas riwayat dan baris, serta layarnya diperiksa lewat tes otomatis dengan proses tiruan. Bentuk perintah siap pakai dicocokkan dengan kode sumber Android 13. Yang belum terbukti:

- Sambungan ADB kedua di samping milik pembersih, dan terminal lewat Shizuku dan root.
- Skrip pembungkusnya di `mksh` milik Android. Yang sudah dicoba `bash` dan `dash` di PC.
- Semua perintah siap pakai di Poco M5s. MIUI bisa menolak `settings put` dan sebagian `pm`.

Versi 1.15.1 memperbaiki angka di cincin Beranda. Dulu File sisa ikut dihitung walau belum dipilih, jadi angkanya tetap ada setelah dibersihkan. Cacat ini dilaporkan dari pemakaian di HP. Perbaikannya diperiksa lewat tes otomatis dan belum diuji di emulator atau HP.

Versi 1.15.0 (tema AMOLED, Terang, dan Ikuti HP, serta empat pilihan efek tekan) belum diuji di emulator atau HP. Kontras warna, semua layar utama di ketiga tema, dan contoh efek yang tidak bisa membersihkan diperiksa lewat tes otomatis. Warna layar awal sebelum aplikasi terbuka belum terbukti. Di Android 11 layar awal itu selalu gelap.

Versi 1.14.1 (tahan Inti 2 detik, efek Runtuh ke dalam, tarik ke bawah untuk memindai, dan bilah navigasi transparan) belum diuji di emulator atau HP. Lama menahan, pembatalan, getaran, jalur pembaca layar, dan jarak isi dari bilah navigasi diperiksa lewat tes otomatis. Kelancaran efek dan bilah navigasi di MIUI belum terbukti.

Versi 1.14.0 (Kunci aplikasi, Cegah menyala lagi, jalur baru Wi-Fi saja, dan Beranda tanpa bilah judul) belum diuji di emulator atau HP. Aturan pola, jeda salah, kunci lagi, dan pengecualiannya diperiksa lewat tes otomatis. Yang belum terbukti:

- Wi-Fi saja lewat rantai firewall 11 di HP yang tidak lagi punya `updateMeteredNetworkDenyList`.
- Kunci aplikasi di HP sungguhan: kecepatan menutup, sidik jari, menyala lagi setelah HP dinyalakan ulang, layar terbagi, dan pembatasan MIUI.
- Apakah pencegahan cukup untuk aplikasi bawaan yang dibangunkan sistem.

Versi 1.13.0 (Izin aplikasi dan Aplikasi berjalan) dicoba pemiliknya di Poco M5s, Android 13. Wi-Fi saja gagal di sana dan jalurnya diganti di 1.14.0. Sebelum itu yang diperiksa hanya aturan dan layarnya lewat tes otomatis, serta bentuk perintahnya dari kode sumber Android 13, 14, dan 15. Yang belum terbukti:

- Sakelar autostart Xiaomi (app-op 10008) dan alamat halaman autostart tiap pembuat HP.
- Pembatasan jaringan di HP sungguhan. Aplikasi membaca daftar aturan Android setelah setiap perubahan dan melaporkan bila tidak berlaku.
- Menyembunyikan, menghentikan, dan angka beban di HP sungguhan, termasuk beban aplikasi ini sendiri selama membacanya.

Versi 1.12.0 (hasil main langsung tampil, geser tab, Pilih semua, hapus semua salinan, dan animasi hapus) diperiksa lewat tes otomatis. Hasil main yang langsung tampil dan geser tab juga sempat dicoba di emulator Android 17. Pilih semua, hapus semua salinan, dan animasi hapus belum diuji di emulator atau HP.

Versi 1.11.0 (Tampilan FPS yang bisa diatur) diuji di emulator Android 17 dengan game contoh: geser, kunci, putar layar, lubang kamera tiruan, dan huruf besar. Belum dicoba di atas game sungguhan atau di HP sungguhan.

Versi 1.10.1 membuat jalur ADB menyambung sendiri saat menyiapkan game, mengukur tanpa Mode Gaming, dan membuka File sisa. Ini diuji di emulator Android 17 dari keadaan debugging nirkabel mati, dan lewat tes otomatis.

Versi 1.10 sudah dicoba di Poco M5s (Android 13). Hasilnya cukup bagus, dengan satu cacat: jalur ADB tidak terpicu saat menyiapkan game. Cacat itu diperbaiki di 1.10.1. Rincian fitur yang dicoba tidak dicatat, jadi daftar di bawah tetap berlaku.

Versi 1.10.0 (Info baterai) diuji di emulator Android 17 dan lewat tes otomatis. Semua fitur dijalankan di emulator itu lewat ADB bawaan. Jalur Shizuku dan root tidak diuji di versi ini. Penanganan Shizuku yang berhenti di tengah perintah hanya diperiksa lewat tes otomatis. Yang belum dipastikan di HP sungguhan:

- Angka arus yang sebenarnya. Emulator selalu menjawab 900 mA, dan sebagian HP memakai satuan atau tanda yang berbeda; aturannya baru diuji lewat tes.
- Kesehatan dari penghitung muatan. Di emulator, persen baterai diubah dengan perintah dan yang teruji adalah cara menjumlahkan arus.
- HP Samsung (One UI), HP dengan baterai dua sel, layar lipat, dan tablet. Kodenya sudah diperiksa untuk itu dan layarnya diuji di berbagai ukuran, tetapi belum ada HP seperti itu yang dicoba.
- Android 11 sampai 16 selain yang disebut di bawah. Baru diuji lewat tes otomatis.

Versi 1.9.0 (Info HP dan Mode Gaming) baru diuji di emulator Android 17 dengan game contoh, lewat ADB bawaan, dan lewat tes otomatis. Yang belum terbukti di HP sungguhan:

- Ketajaman gambar. Android 17 menolak perubahan ini dari shell, jadi cara untuk Android 12 dan 13 baru diuji lewat tes otomatis.
- Pembacaan FPS pada game sungguhan, dan apakah Mode Gaming membantu. Laporan perbandingan dibuat untuk menjawabnya di tiap HP.
- Mode Gaming lewat Shizuku dan root.
- Kecepatan inti, beban GPU, dan sensor di Info HP. Emulator tidak membuka sebagian nilainya.

Versi 1.8.0 (file sisa di `Android/media`, folder kosong, dan grid fitur) baru diuji di emulator Android 17 dan lewat tes otomatis, belum di Poco M5s.

Pemilik mencoba 1.7.1 di Poco M5s (MIUI 14, Android 13) dan menyatakan berfungsi baik, tanpa
rincian langkahnya. Selebihnya diuji di emulator Android 17 dan lewat tes otomatis. Hasil di HP
belum dicatat satu per satu untuk hal berikut:

- Menghapus aplikasi bawaan, keadaannya setelah HP dinyalakan ulang, dan nasib pembaruannya. Emulator menolaknya tanpa root (`only root can delete system app for a particular user`). Yang terbukti di emulator: penolakannya dilaporkan, aplikasi yang dipasang sendiri terhapus, dan `install-existing` memulihkan.
- Penyandingan ADB bawaan dan Sambung otomatis.
- Jalur Shizuku setelah kodenya disusun ulang di 1.4.0.
- Jalur root. Emulatornya tidak di-root, jadi jalur ini belum pernah dijalankan sungguhan.
- Penghapusan lewat Analisis penyimpanan, termasuk tanggal sampah di Riwayat.
- Pencarian dan penghapusan File duplikat, termasuk lamanya pada penyimpanan yang besar.
- Kartu SD dan USB sungguhan. Kartu SD diuji dengan kartu virtual di emulator; USB, kartu yang dijadikan memori internal, dan kartu yang hanya bisa dibaca baru diuji lewat tes otomatis.
- Versi armeabi-v7a belum pernah dijalankan di perangkat mana pun.

## Susunan

- `lib/ui` layar dan `CleanerViewModel`; `lib/ui/core` animasi cincin "Inti".
- `lib/data` repository dan jembatan Pigeon ke Kotlin.
- `CleanerEngine.kt` memindai, mengukur, dan menghapus file yang dipilih.
- `CacheFolders.kt` menyusun ukuran per folder sebelum dan sesudah; `ResultStore.kt` menyimpan hasil terakhir.
- `lib/ui/breakdown.dart` pengelompokan dan urutan rincian; `lib/ui/bars.dart` bar neon.
- `lib/ui/{welcome,mode,history}_screen.dart` layar pembuka, mode pembersihan, dan Riwayat.
- `DeletionGate.kt` menyimpan mode dan satu-satunya jalan menghapus file di proses aplikasi (`FileRemover`); `Safety.kt` memegang satu gerbang dan satu Riwayat untuk seluruh proses.
- `HistoryStore.kt` catatan penghapusan, satu berkas per kejadian dengan format bernomor versi.
- `lib/ui/analyzer` penganalisis penyimpanan; `StorageTree.kt` membaca file nyata, `StorageAnalyzer.kt` mengukur dan menghapus pilihan, `TrashBin.kt` memindahkan media ke sampah Android.
- `Volumes.kt` daftar penyimpanan dari Android (memori internal, kartu SD, USB) dan kabar pasang atau lepas.
- `DuplicateFinder.kt` mencari file berisi sama; `DuplicateRules.kt` pengecualian, pilihan, dan perbandingan ulang; `DuplicateCleaner.kt` menjalankannya dan mencatat Riwayat.
- `OutsideOpener.kt` pratinjau, membuka file di aplikasi lain, dan empat alamat di Dukung pengembang.
- `ShellOperations.kt` daftar tetap pekerjaan di proses shell: `pm trim-caches`, folder cache, dan folder sisa.
- `ShellAccess.kt` memilih jalur. `ShizukuGateway.kt`, `AdbExecutor.kt`, dan `RootExecutor` (`Paths.kt`) menyambungkannya.
- `ShellLink.kt` bahasa antara aplikasi dan `ShellMain`, proses `app_process` untuk jalur ADB dan root.
- `AdbClient.kt` kunci ADB, penyandingan, dan batas 127.0.0.1; `PairingService.kt` menerima kode lewat notifikasi.
- `EmptyFolders.kt` mencari folder kosong dan memeriksanya lagi sebelum dihapus.
- `lib/ui/device` layar Info HP; `DeviceInfo.kt` dan `CpuReading.kt` membaca nilainya.
- `lib/ui/battery` layar Info baterai; `BatteryInfo.kt` membaca nilainya, `BatteryRules.kt` aturan mengukur, `Charging.kt` layanan dan penyimpanan sesi.
- `lib/ui/game` layar Mode Gaming. `GameSession.kt` alur satu sesi, `GameService.kt` layanan dan angka FPS selama main, `FpsOverlay.kt` dan `FpsRules.kt` tampilan FPS di atas game, `GameStore.kt` setelan, keadaan awal HP, dan laporan.
- `GameRules.kt` kategori, setelan awal, dan aplikasi yang boleh ditutup; `GameShell.kt` dan `FrameReading.kt` pekerjaannya di proses shell.
- `lib/ui/access` layar Izin aplikasi dan Aplikasi berjalan. `AppControl.kt` alur dan pilihan tersimpan, `AccessRules.kt` pengaman dan penghitungan beban, `PhoneShell.kt` pekerjaannya di proses shell, `StayStopped.kt` mencegah aplikasi menyala lagi.
- Terminal ADB: `TerminalRules.kt` pemeriksaan perintah; `TerminalLink.kt` proses di sisi shell dan protokolnya; `Terminal.kt` sisi aplikasi; `lib/ui/terminal/` layar, perintah siap pakai, dan pembaca hasilnya.
- Kunci aplikasi: `LockRules.kt` aturan pola, jeda, dan kunci lagi; `Locks.kt` penyimpanan dan izin; `LockService.kt` melihat aplikasi di depan; `LockPanel.kt` dan `LockActivity.kt` layarnya; `lib/ui/access/lock_tab.dart` pengaturannya.
- `PhoneRoles.kt` aplikasi bawaan yang sedang dipakai HP (telepon, pesan, papan ketik, dan lainnya), dipakai Manajer aplikasi dan Mode Gaming.
- `lib/ui/shell` Beranda: cincin dan grid semua fitur (`feature_grid.dart`). `hold_core.dart` cara menahan Inti; efeknya di `lib/ui/core/collapse.dart`, dan `hold_painter.dart` untuk HP yang animasinya mati.
- `SafeFileRules.kt` satu-satunya penentu file sampah; `StorageRules.kt` membatasi penghapusan dari penganalisis.

## Mode dan Riwayat

- Mode bawaan Hanya cache. Semua penghapusan file ditolak di Kotlin tepat sebelum dijalankan, apa pun yang diminta layar. Mode yang tidak terbaca dianggap Hanya cache.
- Mode Lengkap perlu persetujuan, dan mode tidak bisa berubah selama menghapus.
- Tes `tidak ada penghapusan file di luar gerbang` gagal bila ada kode baru yang menghapus file tanpa lewat gerbang.
- Riwayat ditulis ke disk sebelum penghapusan. Bila gagal ditulis, tidak ada yang dihapus. Proses yang terputus tampil sebagai "Terputus, hasil tidak lengkap".
- Riwayat ada di `noBackupFilesDir`: 100 catatan terakhir, sampai 5.000 file per catatan. Nama file tidak ditulis ke log.
- Yang dihapus `pm trim-caches` ditentukan Android. Selain cache aplikasi, Android dapat ikut membuang berkas sementara miliknya sendiri.

## Aturan penghapusan

- File sisa tidak pernah tercentang otomatis, dan pembersihan pertama wajib lewat Rincian.
- APK hanya dari folder Download di memori internal. APK di folder lain dan di kartu SD tidak dipindai, ditampilkan, atau dihapus sebagai sisa, walau diminta langsung. Status pemasangannya dibaca dari isi file; paket gabungan (APKS, APKM, XAPK) tampil sebagai Tidak terbaca.
- Log dan file sementara harus berumur lebih dari satu hari.
- Sisa aplikasi yang dicopot diambil dari `Android/data`, `Android/obb`, dan `Android/media`, kecuali WhatsApp. Yang di `Android/media` dipisahkan karena bisa berisi foto pribadi, dan ditolak bila isinya berubah sejak dipindai. Sebelum menghapus, daftar aplikasi terpasang dibaca lagi.
- Folder kosong hanya di memori internal, dan ditampilkan sebagai induk teratasnya. Folder standar tingkat atas, `DCIM/Camera`, isi `Android`, WhatsApp, cadangan, folder tersembunyi, yang berisi file tersembunyi, yang tidak terbaca, dan yang berubah dalam 24 jam dilewati.
- Folder kosong dihapus satu per satu dari yang terdalam, tidak pernah rekursif. Sistem menolak menghapus folder yang ternyata berisi. Hampir tidak ada ruang yang bertambah.
- Foto, video, dokumen, cadangan, dan folder WhatsApp tidak dipindai sebagai sampah.
- Setiap file diperiksa lagi tepat sebelum dihapus. File yang berubah sejak dipindai dilewati.
- `pm clear` tidak pernah dipakai karena menghapus data dan akun aplikasi.
- Penganalisis tidak memilih apa pun sendiri. Foto, video, dan audio yang dikenal MediaStore masuk sampah Android; file lain dihapus permanen setelah konfirmasi.
- Folder inti, isi `Android`, sampah Android, dan folder WhatsApp tidak bisa dihapus sebagai satu folder. Tautan simbolik tidak diikuti.

## Kartu SD

- Lokasi kartu selalu ditanyakan ke Android lewat `StorageManager`, tidak pernah ditulis tetap di kode.
- Tiap penyimpanan punya bar, total, dan ruang kosong sendiri. Baris Aplikasi dan Sistem hanya ada di memori internal; di kartu, selisih yang tidak bisa dirinci ditulis apa adanya.
- Aturan folder yang dilindungi berlaku di setiap penyimpanan. Kartu yang hanya bisa dibaca tidak bisa dihapus isinya.
- Bila kartu dilepas saat dipindai, hasilnya dibuang. Bila dilepas saat menghapus, Riwayat mencatat "Terputus" dan jumlah file yang tidak diketahui hasilnya.
- Pembersihan cache dan file sisa tidak menyentuh kartu.

## File duplikat

- Duplikat berarti seluruh isinya sama: ukuran, lalu hash awal, tengah, dan akhir, lalu SHA-256 penuh.
- File kosong, tautan simbolik, `Android/data`, `Android/obb`, dan tempat sampah (Android maupun galeri) dilewati.
- Tidak ada yang tercentang otomatis. Kelompok yang semua salinannya dipilih ditolak di Kotlin.
- Tepat sebelum menghapus, isi file dibandingkan byte demi byte dengan salinan yang disimpan. Bila salinan itu hilang, berubah, atau ternyata file yang sama, penghapusan ditolak. Pengecualiannya hanya kelompok yang Anda pilih semua salinannya: itu perlu dua persetujuan, dan sisi Android menolaknya bila persetujuan untuk kelompok itu tidak ada.
- Untuk media di galeri, pemeriksaan itu dilakukan tepat sebelum permintaan ke Android. Setelah masuk sampah, salinan yang disimpan diperiksa lagi.
- Semua jalur penghapusan bergiliran lewat `Safety.turn`.
- Layar menampilkan 1.000 kelompok terbesar; totalnya tetap menghitung semua.

## Manajer aplikasi

- Menghapus dengan `pm uninstall --user`, memulihkan dengan `cmd package install-existing --user`, satu per satu. Setelah tiap perintah, keadaannya dibaca lagi dari Android; balasan perintah saja tidak dipercaya.
- Hanya di mode Lengkap. Memulihkan boleh di kedua mode.
- `AppReading.kt` satu-satunya pembaca ukuran aplikasi. Di Android 13, `storageUuid` bisa null walau tidak didokumentasikan; satu aplikasi yang gagal dibaca tidak boleh menggagalkan daftar.
- `AppRules.kt` memegang paket yang dikunci beserta alasannya, dan memeriksanya lagi tepat sebelum tiap penghapusan. Daftar tetapnya juga diperiksa di proses shell.
- Berisiko dan Belum dikenal perlu persetujuan per aplikasi. Paket yang tidak ada di daftar tidak pernah disebut aman; bila daftarnya rusak, semuanya Belum dikenal.
- Tingkat risiko berasal dari `android/app/src/main/res/raw/uad_lists.json`, salinan utuh `resources/assets/uad_lists.json` dari [Universal Android Debloater NG](https://github.com/Universal-Debloater-Alliance/universal-android-debloater-next-generation) pada commit `3ad76093ac019a39a71a0bb36c34fcd348031762` (23 Desember 2026), SHA-256 `bf4afd3107a6fe3c8dcce4835b563dcc9a7257b962cb0c9a8b75aad1749a3015`. Lisensinya GPL-3.0, teksnya di `assets/licenses/uad-ng-gpl-3.0.txt`. Tidak ada yang diunduh saat aplikasi berjalan.
- `AppChanger.kt` menjalankan dan mencatat Riwayat; `AppManager.kt` membaca daftar aplikasi dari Android; layarnya di `lib/ui/apps`.

## Info HP

- Semua nilai dibaca dari HP saat layarnya terbuka. Yang ditolak HP ditulis "Tidak dibuka oleh HP ini", tidak ditebak.
- Tidak ada yang dikirim atau disimpan.

## Info baterai

- Arus, tegangan, dan suhu dibaca langsung selama layarnya terbuka. Arus adalah arus bersih di baterai, bukan keluaran pengisi daya. Satuan dan tandanya dipelajari dari bacaan HP itu sendiri.
- Kesehatan dihitung dari pengisian yang dimulai pengguna lewat Mulai ukur: muatan yang masuk dibagi kenaikan persen. Sesi harus naik paling sedikit 40% tanpa dicabut, dan persentase baru tampil setelah tiga sesi yang sah.
- Muatan diambil dari penghitung baterai bila terbukti sungguhan, selain itu dari jumlah arus. Hasil di luar 30 sampai 130% kapasitas saat baru dibuang.
- Selama mengukur, layanan berjalan paling lama 12 jam dengan pemberitahuan, dan berhenti sendiri bila dicabut, penuh, atau persennya tidak naik 45 menit.
- HP dengan baterai dua sel bisa melaporkan arus satu sel saja, sehingga hasilnya sekitar separuh. Layarnya memberi tahu bila hasilnya mencurigakan seperti itu.
- Catatan baterai Android ("Menurut Android") hanya tampil bila ada jalur pembersih, dan hanya dibaca.

## Samsung dan HP lain

- Knox, Folder Aman, peluncur One UI, dan penyedia kontak serta media Samsung selalu dikunci di Manajer aplikasi, apa pun isi daftar risikonya.
- Good Lock dan aplikasi lain buatan Samsung dianggap bagian dari HP, jadi tidak ditutup oleh Mode Gaming.
- [Auto Blocker](https://www.samsung.com/us/support/answer/ANS10003636) di One UI menolak APK dari luar toko, jadi harus dimatikan dulu untuk memasang aplikasi ini. Itu menurunkan perlindungan HP; nyalakan lagi setelah selesai. Pengaruhnya pada ADB bawaan belum diuji.

## Mode Gaming

- Tidak menghapus apa pun. Yang dilakukan: menutup aplikasi latar dengan `am kill`, meminta mode performa Android untuk game itu, mematikan penghemat baterai, lalu mengukur.
- Mode ini tidak menaikkan kecepatan CPU atau GPU, tidak menghilangkan batas panas, dan tidak melewati kecepatan layar.
- Notifikasi tidak dibisukan. Aplikasi yang ditutup dengan `am kill` tetap bisa menerima pesan, dan yang ada di "Tidak pernah ditutup" tidak disentuh. Aplikasi bawaan HP, telepon, pesan, papan ketik, aksesibilitas, VPN aktif, dan Shizuku selalu dijaga. Bila daftar itu tidak terbaca lengkap, tidak ada yang ditutup.
- Jumlah yang ditutup hanya menghitung proses yang terbukti hilang.
- Keadaan awal HP disimpan ke disk sebelum diubah, dan dikembalikan setelah selesai atau lima menit di luar game. Bila aplikasi ini mati di tengah sesi, pengembalian dilakukan saat aplikasi dibuka lagi.
- Mode performa hanya berlaku pada game yang mendukungnya, dan dibaca ulang dari Android sebelum disebut aktif. Ketajaman gambar hanya bisa diatur bila Android mengizinkannya.
- Empat kategori: MOBA, Shooter, Racing, dan Sport. Game yang tidak dikenal masuk "Tanpa kategori". Pilihan sendiri selalu menang.
- FPS dihitung dari waktu tampil tiap frame di SurfaceFlinger. Layar yang diam tidak dihitung sebagai 0 FPS.
- Angka FPS di pojok layar mati sejak awal, dan izinnya baru diminta saat dinyalakan.
- Tampilan FPS diatur di satu halaman untuk semua game: ukuran, transparansi, isi, posisi, dan kunci. Posisi tegak dan mendatar disimpan terpisah. Kepekatannya paling tinggi 80%, karena di atas itu Android 12 ke atas menahan sentuhan ke game. Saat tidak dikunci, sentuhan tepat di angkanya dipakai untuk menggeser.

## Membersihkan dari Beranda

- Tahan lubang hitam 2 detik penuh. Melepas, menggeser, atau menggulir sebelum itu membatalkannya. Pembaca layar dan papan ketik mendapat pertanyaan konfirmasi sebagai gantinya.
- Tarik Beranda ke bawah untuk memindai lagi. Ketuk Cache aplikasi untuk melihat rinciannya.

## Tampilan

- Buka titik tiga > Tampilan. Tema: Gelap (bawaan), AMOLED, Terang, atau Ikuti HP.
- Efek tekan: Runtuh ke dalam (bawaan), Cincin terisi, Gelombang menutup, atau Lompat ruang. Contohnya bisa ditahan di layar itu dan tidak membersihkan.
- Semua warna ada di `lib/ui/theme.dart`. Layar kunci memakai salinannya di `Appearance.kt`, dan tes memastikan keduanya sama.

## Izin aplikasi

- **Autostart** hanya ada di HP Xiaomi, Redmi, dan POCO yang membuka sakelarnya. Di HP lain yang tersedia adalah Batasi latar belakang milik Android.
- **Jaringan** butuh Android 13. Diblokir menutup semua jaringan; Wi-Fi saja menutup jaringan berbayar, yaitu data seluler dan Wi-Fi yang ditandai berbayar. Android menghapus aturan ini setiap HP dinyalakan ulang. Pilihannya disimpan, dipasang lagi bila jalurnya sudah tersambung, atau lewat tombol Pasang lagi.
- **Sembunyikan** menonaktifkan aplikasi (`pm disable-user`), jadi aplikasinya berhenti total tanpa notifikasi. Datanya tetap ada. Tampilkan semua lagi sebelum mencopot Aktype Clean Pro. Bila terlanjur: `adb shell pm enable --user 0 nama.paket`.
- Aplikasi ini, Shizuku, komponen jaringan, dan aplikasi beridentitas sistem tidak bisa dibatasi. Yang berbagi identitas dengan aplikasi lain tidak bisa dibatasi jaringannya.

## Kunci aplikasi

- Ini penghalang, bukan enkripsi. Isi aplikasi bisa terlihat sekejap, notifikasinya tetap tampil, dan orang yang bisa menghentikan atau mencopot Aktype Clean Pro bisa melewatinya.
- Polanya disimpan sebagai hash PBKDF2 bergaram yang disegel kunci HMAC di Android Keystore. Setelah 5 kali salah ada jeda 30 detik yang berlipat sampai 15 menit, dan tetap berlaku setelah HP dinyalakan ulang.
- Aplikasi di depan dibaca dari akses penggunaan setiap 0,3 detik, hanya selama layar menyala dan ada aplikasi yang dikunci.
- Aktype Clean Pro, Setelan, peluncur, papan ketik, telepon, dan jam tidak bisa dikunci.
- Lupa pola: Izin aplikasi, Kunci, Lupa pola, lalu buka dengan kunci layar HP. Bila layar kuncinya bermasalah: hentikan Aktype Clean Pro dari Setelan, atau `adb shell am force-stop id.abukania.aktype_clean_pro`.

## Aplikasi berjalan

Dibaca tiap 3 detik hanya selama layarnya terlihat. RAM tiap aplikasi adalah RSS dikurangi bagian bersama, jadi memori bersama tidak terhitung dua kali. CPU adalah bagian dari seluruh inti. Hentikan sekarang memakai penghentian paksa, hanya lewat ketukan di halaman itu, dan melaporkan bila aplikasinya menyala lagi. Hentikan dan cegah menyala lagi juga mematikan autostart, membatasi latar belakang, dan menurunkan prioritasnya. Keadaan semula disimpan dan dikembalikan dari daftar Dicegah menyala.

## Terminal ADB

- Setara dengan `adb shell`, lewat jalur yang dipilih di halaman Izin. Awalan `adb shell` boleh ditulis; perintah `adb` lain adalah perintah PC dan hanya dijelaskan.
- Ini satu-satunya tempat teks bebas sampai ke shell. Prosesnya terpisah dari pembersih dan hanya bisa dimulai dari layarnya.
- Folder dari `cd` dan variabel bertahan ke perintah berikutnya. Alias, fungsi, dan proses dengan `&` tidak. Program layar penuh seperti `vi` tidak didukung.
- Hentikan dan keluar dari layar mengakhiri semua proses perintah itu. Proses yang dijalankan lewat `su` di dalam shell biasa mungkin tidak bisa dihentikan dari sini.
- Perintah yang dikenali berisiko selalu ditanyakan, beserta akibatnya. Pemeriksaan ini tidak menangkap semuanya.
- Yang disimpan hanya 100 perintah terakhir, di HP ini. Hasilnya dibatasi 5.000 baris atau 1 juta karakter dan hilang saat layar ditutup.
- Debugging nirkabel tidak dimatikan selama layarnya terbuka, lalu dikembalikan seperti semula.

## Dukung pengembang

- Hanya empat alamat di `SupportLinks` yang bisa dibuka, lewat browser atau aplikasi terkait. Tidak ada WebView, pelacakan, atau ajakan yang muncul sendiri.

## Jalur pembersih

- Otomatis: Shizuku bila aktif, lalu ADB bawaan bila tersanding, lalu root bila sudah disetujui. Pilihan manual tidak pernah diganti diam-diam.
- Jalur hanya berpindah bila gagal tersambung, tidak pernah di tengah penghapusan.
- Izin INTERNET hanya untuk soket ke 127.0.0.1. Alamat lain ditolak di `Loopback` dan diuji.
- Kunci ADB ada di `noBackupFilesDir`, dan seluruh data aplikasi dikecualikan dari cadangan.
- Sambung otomatis memberi aplikasi ini sendiri WRITE_SECURE_SETTINGS setelah disetujui. Debugging nirkabel dinyalakan hanya untuk pemindaian atau pembersihan yang dimulai pengguna, lalu dimatikan lagi.

## Tanpa gimik

- Angka selama menghapus hanya kenaikan ruang kosong yang terukur (`watchFreeSpace`). Tidak ada persentase dari waktu animasi.
- Efek berhasil hanya muncul bila ada yang terhapus, ruang kosong naik, dan tidak ada yang gagal (`succeeded`).
- Sebelum/Sesudah hanya memutar ulang hasil tersimpan.

## Lisensi

Hak cipta (C) 2026 Aktype Studio.

Kode aplikasi ini berlisensi [GNU General Public License v3.0](LICENSE). Anda boleh memakai,
mengubah, dan menyebarkannya, asal hasil yang disebarkan juga terbuka dengan lisensi yang sama.
Aplikasi ini diberikan tanpa jaminan apa pun.

- Daftar tingkat risiko aplikasi berasal dari [Universal Android Debloater NG](https://github.com/Universal-Debloater-Alliance/universal-android-debloater-next-generation/blob/3ad76093ac019a39a71a0bb36c34fcd348031762/resources/assets/uad_lists.json), commit `3ad76093ac019a39a71a0bb36c34fcd348031762`, juga GPL-3.0.
- Huruf dan pustaka lain memakai lisensinya masing-masing, ada di `assets/licenses`, `assets/fonts`, dan halaman lisensi aplikasi.
