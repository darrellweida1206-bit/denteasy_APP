import 'package:flutter/material.dart';

import 'denteasy_ui.dart';

import 'checkout.dart';
import 'data.dart';
import 'form_pasien.dart';
import 'profile_page.dart';
import 'pembayaran_page.dart';
import 'supabase_service.dart';

class RingkasanPage extends StatefulWidget {
  const RingkasanPage({
    super.key,
    required this.pesanan,
    required this.api,
    required this.email,
    required this.onBerhasil,
  });
  final Checkout pesanan;
  final SupabaseService api;
  final String? email;
  final VoidCallback onBerhasil;
  @override
  State<RingkasanPage> createState() => _RingkasanPageState();
}

class _RingkasanPageState extends State<RingkasanPage> {
  late Future<Map<String, dynamic>> nama = widget.api.loadProfilPesanan();

  Future<void> lanjut() async {
    if (!widget.pesanan.slot.mulai.isAfter(DateTime.now())) {
      Navigator.pop(context, PerbaikanCheckout.jadwal);
      return;
    }
    final perbaikan = await Navigator.push<PerbaikanCheckout>(
      context,
      MaterialPageRoute(
        builder: (_) => PembayaranPage(
          pesanan: widget.pesanan,
          api: widget.api,
          onBerhasil: widget.onBerhasil,
        ),
      ),
    );
    if (mounted && perbaikan != null) Navigator.pop(context, perbaikan);
  }

  @override
  Widget build(BuildContext context) {
    final pesanan = widget.pesanan;
    final tema = Theme.of(context);

    return FutureBuilder<Map<String, dynamic>>(
      future: nama,
      builder: (context, snapshot) {
        return Scaffold(
          appBar: AppBar(title: const Text('Ringkasan reservasi')),
          body: SafeArea(
            bottom: false,
            child: DaftarHalaman(
              children: [
                Panel(
                  color: tema.colorScheme.primaryContainer,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.event_available_outlined,
                        color: biruDentEasy,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Jadwal kunjungan',
                              style: tema.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 8),
                            Text(pesanan.namaDokter),
                            Text(
                              '${tanggalKlinik(waktuWib(pesanan.slot.mulai))} · ${pesanan.slot.rentang}',
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${pesanan.menit} menit · Lokasi demo Klinik Gigi Sehat',
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Text(pesanan.slot.aturanBatal),
                const SizedBox(height: 12),
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Pasien', style: tema.textTheme.titleMedium),
                      const SizedBox(height: 8),
                      if (snapshot.connectionState == ConnectionState.waiting)
                        const LinearProgressIndicator()
                      else if (snapshot.hasError) ...[
                        const Text('Nama pasien gagal dimuat.'),
                        TextButton(
                          onPressed: () => setState(
                            () => nama = widget.api.loadProfilPesanan(),
                          ),
                          child: const Text('Coba lagi'),
                        ),
                      ] else if (snapshot.hasData)
                        Text(snapshot.data!['full_name'] as String),
                      Text(widget.email ?? '—'),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                Text('Layanan yang dipilih', style: tema.textTheme.titleLarge),
                const SizedBox(height: 10),
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (indeks, item) in pesanan.items.indexed) ...[
                        if (indeks > 0) const Divider(height: 24),
                        Text(
                          item.layanan.nama,
                          style: tema.textTheme.titleMedium,
                        ),
                        Text(
                          '${formattingHarga(item.layanan.harga)} · ${item.layanan.durasi} menit',
                        ),
                        for (final addon in item.addons)
                          Text(
                            '${addon.nama} · ${formattingHarga(addon.harga)}',
                          ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Total estimasi ${formattingHarga(pesanan.total)}',
                        style: tema.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Deposit simulasi 30% · ${formattingHarga(pesanan.deposit)}',
                      ),
                      Text(
                        'Estimasi sisa bayar · ${formattingHarga(pesanan.total - pesanan.deposit)}',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: AreaTindakan(
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: !snapshot.hasData
                    ? null
                    : validasiTelepon(snapshot.data!['phone']) == null
                    ? lanjut
                    : () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ProfilePage(
                              supabase: widget.api.supabase,
                              user: widget.api.supabase.auth.currentUser!,
                              onPengingatBerubah: () {},
                            ),
                          ),
                        );
                        if (mounted) {
                          setState(() => nama = widget.api.loadProfilPesanan());
                        }
                      },
                child: Text(
                  snapshot.hasData &&
                          validasiTelepon(snapshot.data!['phone']) != null
                      ? 'Lengkapi nomor telepon'
                      : 'Lanjut ke pembayaran',
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
