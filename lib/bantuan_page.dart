// REFERENSI
// Paket url_launcher, membuka tautan di aplikasi lain.
// https://pub.dev/packages/url_launcher
// Dokumentasi WhatsApp Click to Chat, format tautan wa.me.

import 'package:flutter/material.dart';

import 'denteasy_ui.dart';

import 'package:url_launcher/url_launcher.dart';

// Membuat tautan WhatsApp wa.me berisi pesan awal. Mengembalikan null jika nomor tidak valid.
Uri? tautanBantuan(String nomor, bool reservasi) {
  final angka = nomor.trim().replaceFirst(RegExp(r'^\+'), '');
  if (!RegExp(r'^[1-9][0-9]{7,14}$').hasMatch(angka)) return null;
  return Uri.https('wa.me', '/$angka', {
    'text': reservasi
        ? 'Halo, saya perlu bantuan mengubah atau membatalkan reservasi DentEasy.'
        : 'Halo, saya ingin bertanya tentang reservasi DentEasy.',
  });
}

// Halaman bantuan untuk menghubungi klinik lewat WhatsApp.
class BantuanPage extends StatefulWidget {
  const BantuanPage({
    super.key,
    this.terkaitReservasi = false,
    this.pembuka,
    this.nomor = const String.fromEnvironment(
      'DENTEASY_WHATSAPP_NUMBER',
      defaultValue: '6281247951402',
    ),
  });
  final Future<bool> Function(Uri)? pembuka;
  final bool terkaitReservasi;
  final String nomor;

  @override
  State<BantuanPage> createState() => _BantuanPageState();
}

class _BantuanPageState extends State<BantuanPage> {
  bool membuka = false;
  bool gagal = false;

  // Membuka WhatsApp memakai url_launcher. Jika gagal, pasien diminta menyalin nomor dan membuka chat
  // sendiri.
  Future<void> bukaChat() async {
    if (membuka) return;
    setState(() {
      membuka = true;
      gagal = false;
    });
    final url = tautanBantuan(widget.nomor, widget.terkaitReservasi)!;
    bool terbuka;
    try {
      terbuka =
          await (widget.pembuka?.call(url) ??
              launchUrl(url, mode: LaunchMode.externalApplication));
    } catch (_) {
      terbuka = false;
    }
    if (!mounted) return;
    setState(() {
      membuka = false;
      gagal = !terbuka;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Bantuan Klinik')),
      body: SafeArea(
        child: DaftarHalaman(
          lebarMaksimal: 520,
          children: [
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const IkonDentEasy(Icons.chat_outlined),
                  const SizedBox(height: 12),
                  Text('Kontak klinik', style: tema.textTheme.titleLarge),
                  const SizedBox(height: 6),
                  if (tautanBantuan(widget.nomor, false) != null) ...[
                    SelectableText(widget.nomor),
                    const Text(
                      'Periksa pesan di WhatsApp sebelum mengirimkannya.',
                    ),
                  ] else
                    const Text('Nomor WhatsApp klinik belum dikonfigurasi.'),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: membuka || tautanBantuan(widget.nomor, false) == null
                  ? null
                  : bukaChat,
              icon: const Icon(Icons.open_in_new),
              label: Text(membuka ? 'Membuka…' : 'Hubungi via WhatsApp'),
            ),
            if (gagal) ...[
              const SizedBox(height: 12),
              const PesanPanel(
                'WhatsApp gagal dibuka. Salin nomor klinik di atas dan buka chat secara manual.',
                ikon: Icons.info_outline,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
