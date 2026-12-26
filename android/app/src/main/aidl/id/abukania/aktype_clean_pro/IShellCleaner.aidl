package id.abukania.aktype_clean_pro;

// Salinan ShellOperations untuk Shizuku. Tidak ada cara mengirim perintah shell bebas.
interface IShellCleaner {
    // Kode transaksi yang dipakai Shizuku untuk menghentikan layanan.
    void destroy() = 16777114;

    String trimCaches() = 1;
    String[] listOrphans(in String[] knownPackages) = 2;
    String deleteOrphan(String path) = 3;
    String[] listCacheFolders(in String[] packages) = 4;
    String identify() = 5;
    String allowAutoConnect() = 6;
    String removeApp(int user, String packageName) = 7;
    String restoreApp(int user, String packageName) = 8;
}
