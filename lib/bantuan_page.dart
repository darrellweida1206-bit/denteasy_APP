import 'package:flutter/material.dart';

import 'denteasy_ui.dart';

import 'package:url_launcher/url_launcher.dart';

class BantuanPage extends StatefulWidget {
  const BantuanPage({super.key});

  @override
  State<BantuanPage> createState() => _BantuanPageState();
}

class _BantuanPageState extends State<BantuanPage> {
  bool membuka = false;
  bool gagal = false;

  Future<void> bukaPeta() async {
    if (membuka) return;
    setState(() {
      membuka = true;
      gagal = false;
    });
    final url = Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': 'klinik gigi',
    });
    bool terbuka;
    try {
      terbuka = await launchUrl(url, mode: LaunchMode.externalApplication);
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
                  const IkonDentEasy(Icons.place_outlined),
                  const SizedBox(height: 12),
                  Text('Lokasi demo', style: tema.textTheme.titleLarge),
                  const SizedBox(height: 6),
                  const Text(
                    'Klinik Gigi Sehat · satu cabang demo. Peta referensi membuka pencarian umum klinik gigi.',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: membuka ? null : bukaPeta,
              icon: const Icon(Icons.open_in_new),
              label: Text(membuka ? 'Membuka…' : 'Peta referensi'),
            ),
            if (gagal) ...[
              const SizedBox(height: 12),
              const PesanPanel(
                'Maps atau browser gagal dibuka. Pastikan salah satunya tersedia, lalu coba lagi.',
                ikon: Icons.info_outline,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
