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
    final warna = tema.colorScheme;
    final (latar, aksen, ikon) = switch (reservasi.status) {
      'completed' => (warna.primaryContainer, warna.primary, Icons.task_alt),
      'cancelled' => (
        Color.alphaBlend(
          warna.errorContainer.withValues(alpha: .42),
          warna.surface,
        ),
        warna.error,
        Icons.event_busy_outlined,
      ),
      'no_show' => (
        latarTidakHadir,
        warnaTidakHadir,
        Icons.person_off_outlined,
      ),
      _ => (
        null,
        warna.primary,
        reservasi.mendatang(sekarang)
            ? Icons.event_available_outlined
            : Icons.history,
      ),
    };
    return Card(
      color: latar,
      shape: latar != null
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: aksen.withValues(alpha: .24)),
            )
          : null,
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        leading: latar != null
            ? SizedBox(width: 42, child: Icon(ikon, color: aksen))
            : IkonDentEasy(ikon),
        title: Text(reservasi.dokter, style: tema.textTheme.titleMedium),
        subtitle: Text(
          '${reservasi.mendatang(sekarang) ? reservasi.jadwal : reservasi.slot.rentang}\n${reservasi.kode} · $status',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => bukaDetail(reservasi),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sekarang = DateTime.now();
    final mendatang = daftar.where((r) => r.mendatang(sekarang));
    final riwayat = kelompokKunjungan(
      daftar.where((r) => !r.mendatang(sekarang)),
      (r) => r.slot.mulai,
      hariTerbaruDulu: true,
    );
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
                for (final hari in riwayat.entries) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 8),
                    child: Text(
                      MaterialLocalizations.of(context)
                          .formatFullDate(hari.key),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  for (final reservasi in hari.value)
                    kartu(reservasi, sekarang),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
