import 'dart:async';

import 'package:flutter/material.dart';

import 'denteasy_ui.dart';

import 'detail_reservasi_page.dart';
import 'reservasi.dart';
import 'supabase_service.dart';

class RiwayatPage extends StatefulWidget {
  const RiwayatPage({super.key, required this.api});
  final SupabaseService api;

  @override
  State<RiwayatPage> createState() => _RiwayatPageState();
}

class _RiwayatPageState extends State<RiwayatPage> {
  List<Reservasi> daftar = [];
  bool loading = false;
  bool gagal = false;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    loadRiwayat();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> loadRiwayat() async {
    if (loading) return;
    timer?.cancel();
    setState(() {
      loading = true;
      gagal = false;
    });
    try {
      final hasil = await widget.api.loadRiwayat();
      if (!mounted) return;
      setState(() => daftar = hasil);
      jadwalkanStatus();
    } catch (_) {
      if (mounted) setState(() => gagal = true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void jadwalkanStatus() {
    final sekarang = DateTime.now();
    DateTime? berikutnya;
    for (final reservasi in daftar) {
      final waktu = reservasi.perubahanStatusBerikutnya(sekarang);
      if (waktu != null && (berikutnya == null || waktu.isBefore(berikutnya))) {
        berikutnya = waktu;
      }
    }
    if (berikutnya == null) return;
    timer = Timer(berikutnya.difference(sekarang), () {
      setState(() {});
      jadwalkanStatus();
    });
  }

  Future<void> bukaDetail(Reservasi reservasi) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DetailReservasiPage(api: widget.api, id: reservasi.id),
      ),
    );
    if (mounted) await loadRiwayat();
  }

  Widget kartu(Reservasi reservasi, DateTime sekarang) {
    final tema = Theme.of(context);
    final status = reservasi.labelStatus(sekarang);
    final batal = reservasi.status == 'cancelled';
    final warna = tema.colorScheme;
    return Card(
      color: batal
          ? Color.alphaBlend(
              warna.errorContainer.withValues(alpha: .42),
              warna.surface,
            )
          : null,
      shape: batal
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: warna.error.withValues(alpha: .24)),
            )
          : null,
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        leading: batal
            ? SizedBox(
                width: 42,
                child: Icon(Icons.event_busy_outlined, color: warna.error),
              )
            : IkonDentEasy(
                reservasi.mendatang(sekarang)
                    ? Icons.event_available_outlined
                    : Icons.history,
              ),
        title: Text(reservasi.dokter, style: tema.textTheme.titleMedium),
        subtitle: Text('${reservasi.jadwal}\n${reservasi.kode} · $status'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => bukaDetail(reservasi),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sekarang = DateTime.now();
    final mendatang = daftar.where((r) => r.mendatang(sekarang));
    final riwayat = daftar.reversed.where((r) => !r.mendatang(sekarang));
    final judulBagian = Theme.of(context).textTheme.titleLarge;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reservasi'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang reservasi',
            onPressed: loading ? null : loadRiwayat,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: loadRiwayat,
          child: DaftarHalaman(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              if (loading)
                const LinearProgressIndicator()
              else if (gagal) ...[
                const Text(
                  'Reservasi gagal dimuat. Periksa koneksi lalu coba lagi.',
                ),
                TextButton(
                  onPressed: loadRiwayat,
                  child: const Text('Coba lagi'),
                ),
              ] else ...[
                Text('Mendatang', style: judulBagian),
                const SizedBox(height: 10),
                if (mendatang.isEmpty)
                  const PesanPanel(
                    'Belum ada reservasi mendatang.',
                    ikon: Icons.event_outlined,
                  ),
                for (final reservasi in mendatang) kartu(reservasi, sekarang),
                const SizedBox(height: 24),
                Text('Riwayat', style: judulBagian),
                const SizedBox(height: 10),
                if (riwayat.isEmpty)
                  const PesanPanel(
                    'Belum ada riwayat reservasi.',
                    ikon: Icons.history,
                  ),
                for (final reservasi in riwayat) kartu(reservasi, sekarang),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
