# Shizuku membuat kelas ini lewat namanya, di proses lain.
-keep class id.abukania.aktype_clean_pro.ShellCleaner { <init>(...); }

# Dijalankan app_process lewat namanya, sebagai shell atau root.
-keep class id.abukania.aktype_clean_pro.ShellMain { public static void main(java.lang.String[]); }

# Terminal ADB, dengan alasan yang sama.
-keep class id.abukania.aktype_clean_pro.TerminalService { <init>(...); }
-keep class id.abukania.aktype_clean_pro.TerminalMain { public static void main(java.lang.String[]); }

# libadb mencari Conscrypt lewat nama kelas, dan SPAKE2 dipanggil dari kode native.
-keep class org.conscrypt.** { *; }
-dontwarn org.conscrypt.**
-keep class io.github.muntashirakon.crypto.** { *; }
