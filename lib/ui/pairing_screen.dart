import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'cleaner_view_model.dart';
import 'theme.dart';
import 'widgets.dart';

/// Menyandingkan aplikasi ini dengan ADB di HP yang sama, cukup sekali.
class PairingScreen extends StatefulWidget {
  const PairingScreen({required this.model, super.key});
  final CleanerViewModel model;

  @override
  State<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends State<PairingScreen> {
  final _port = TextEditingController();
  final _code = TextEditingController();
  final _connectPort = TextEditingController();
  late final bool _wasPaired;
  bool _notificationsBlocked = false;

  bool get _paired => widget.model.permissions?.adbPaired ?? false;

  @override
  void initState() {
    super.initState();
    _wasPaired = _paired;
  }

  @override
  void dispose() {
    _port.dispose();
    _code.dispose();
    _connectPort.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final started = await widget.model.startPairing();
    if (mounted) setState(() => _notificationsBlocked = !started);
  }

  Future<void> _manual() async {
    FocusScope.of(context).unfocus();
    final done = await widget.model.pairManually(
      port: int.tryParse(_port.text) ?? 0,
      code: _code.text,
      connectPort: int.tryParse(_connectPort.text) ?? 0,
    );
    if (done && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Sandingkan ADB')),
      body: ListenableBuilder(
        listenable: widget.model,
        builder: (context, _) {
          final model = widget.model;
          final xiaomi = model.permissions?.isXiaomi ?? false;
          final wifi = model.permissions?.wifiConnected ?? false;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32).aboveNav(context),
            children: [
              if (_paired && !_wasPaired) ...[
                Text('Sudah tersanding', style: text.titleMedium),
                const SizedBox(height: 4),
                Text(
                  'Kembali ke Izin, lalu tekan Uji sambungan.',
                  style: text.bodyMedium,
                ),
                const SizedBox(height: 20),
              ],
              if (!wifi) const Notice(text: 'Sambungkan Wi-Fi dulu.'),
              for (final (index, step) in [
                xiaomi
                    ? 'Aktifkan Opsi pengembang bila belum: Setelan, Tentang '
                          'ponsel, lalu ketuk Versi OS atau Versi MIUI tujuh kali.'
                    : 'Aktifkan Opsi pengembang bila belum: Setelan, Tentang '
                          'ponsel, lalu ketuk Nomor build tujuh kali. Di Samsung, '
                          'nomornya ada di Informasi perangkat lunak.',
                'Tekan tombol di bawah. Nyalakan Debugging nirkabel dan centang '
                    '"Selalu izinkan di jaringan ini", lalu ketuk namanya '
                    'untuk membuka isinya.',
                'Ketuk Sandingkan perangkat dengan kode penyandingan. '
                    'Biarkan kodenya tetap tampil.',
                'Tarik panel notifikasi dan perluas notifikasi aplikasi ini. '
                    'Ketuk Masukkan kode, lalu tulis 6 angka itu.',
              ].indexed)
                _step(index + 1, step),
              const SizedBox(height: 8),
              NeonButton(
                label: 'Mulai penyandingan',
                color: Neon.cyan,
                onPressed: model.pathBusy ? null : _start,
              ),
              if (_notificationsBlocked) ...[
                const SizedBox(height: 12),
                const Notice(
                  text:
                      'Notifikasi belum diizinkan. Izinkan notifikasi untuk '
                      'aplikasi ini, atau masukkan kode dan port sendiri di '
                      'bawah.',
                ),
              ],
              if (xiaomi) ...[
                const SizedBox(height: 20),
                Text('Khusus MIUI', style: text.titleMedium),
                const SizedBox(height: 4),
                Text(
                  'Kolom kode tidak muncul di notifikasi? Buka Setelan, '
                  'Notifikasi & Pusat kontrol, Gaya notifikasi, lalu pilih '
                  'Android.\n\n'
                  'Uji sambungan atau Sambung otomatis ditolak? Nyalakan '
                  '"Debugging USB (Setelan keamanan)" di Opsi pengembang.',
                  style: text.bodyMedium,
                ),
              ],
              const SizedBox(height: 12),
              ExpansionTile(
                title: const Text('Masukkan kode dan port sendiri'),
                tilePadding: EdgeInsets.zero,
                shape: const Border(),
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Pakai layar terpisah agar dialog kode tetap terbuka. '
                    'Port penyandingan adalah angka setelah titik dua di '
                    'dialog itu.',
                    style: text.bodyMedium,
                  ),
                  const SizedBox(height: 12),
                  _field(_code, 'Kode 6 angka', 6),
                  _field(_port, 'Port penyandingan', 5),
                  _field(_connectPort, 'Port sambungan (boleh kosong)', 5),
                  OutlinedButton(
                    onPressed: model.pathBusy ? null : _manual,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      foregroundColor: Neon.text,
                      side: const BorderSide(color: Neon.magenta),
                    ),
                    child: Text(
                      model.pathBusy ? 'Menyandingkan…' : 'Sandingkan',
                    ),
                  ),
                  if (model.pathFailed) ...[
                    const SizedBox(height: 8),
                    Text(
                      model.pathMessage ?? '',
                      style: text.bodyMedium?.copyWith(color: Neon.orange),
                    ),
                  ],
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _step(int number, String body) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 28,
            child: Text(
              '$number',
              style: text.titleMedium?.copyWith(color: Neon.magenta),
            ),
          ),
          Expanded(child: Text(body, style: text.bodyLarge)),
        ],
      ),
    );
  }

  Widget _field(TextEditingController controller, String label, int length) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(length),
          ],
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
        ),
      );
}
