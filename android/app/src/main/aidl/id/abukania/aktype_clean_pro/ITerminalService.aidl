package id.abukania.aktype_clean_pro;

import android.os.ParcelFileDescriptor;

// Terminal ADB lewat Shizuku, terpisah dari IShellCleaner. Hanya aplikasi ini yang memegang binder-nya.
interface ITerminalService {
    // Kode transaksi yang dipakai Shizuku untuk menghentikan layanan.
    void destroy() = 16777114;

    void open(in ParcelFileDescriptor input, in ParcelFileDescriptor output) = 1;
}
