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
    String[] closeApps(int user, in String[] packages) = 9;
    String setGameMode(int user, String packageName, int scale) = 10;
    // Setelan lama yang kosong dikirim sebagai null.
    String resetGameMode(int user, String packageName, @nullable String previousConfig, int previousMode) = 11;
    String gameModeState(int user, String packageName) = 12;
    String setBatterySaver(boolean on) = 13;
    String[] frameTimes(String packageName) = 14;
    String[] runningApps() = 15;
    String[] learnedCapacity() = 16;
    String[] networkRules() = 17;
    String setNetwork(int user, String packageName, int uid, int mode) = 18;
    String[] startStates(int user, in String[] apps) = 19;
    String setStart(int user, String packageName, int uid, boolean maker, boolean allowed) = 20;
    String setAppEnabled(int user, String packageName, int uid, boolean enabled) = 21;
    String stopApp(int user, String packageName, int uid) = 22;
    String[] systemLoad() = 23;
    int standby(int user, String packageName) = 24;
    String setStandby(int user, String packageName, int uid, int bucket) = 25;
}
