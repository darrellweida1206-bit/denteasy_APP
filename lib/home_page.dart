// REFERENSI
// UTS Moprog, file home_page.dart, kartu layanan, kolom cari, dan membuka halaman detail layanan.
// https://github.com/FerdinandJustin/UTS-Moprog
// Praktikum Pertemuan 11, file main.dart, kolom cari dengan status memuat, gagal, dan
//   hasil kosong.

import 'dart:async';

import 'package:flutter/material.dart';

import 'denteasy_ui.dart';
import 'detail_page.dart';
import 'model_reservasi.dart';
import 'reservasi_pasien_page.dart';
import 'supabase_service.dart';

// Halaman Beranda. Menampilkan pengingat kunjungan, kolom cari, dan daftar layanan.
class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.api,
    required this.email,
    required this.onKeranjangBerubah,
    required this.revisiPengingat,
    this.lonceng,
  });

  final SupabaseService api;
  final String? email;
  final Future<void> Function() onKeranjangBerubah;
  final int revisiPengingat;
  final Widget? lonceng;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Layanan> layanan = [];
  String pencarian = '';
  bool loading = false;
  bool gagal = false;
  // Hasil pembacaan pengingat kunjungan berikutnya, ditampilkan memakai FutureBuilder.
  late Future<Reservasi?> pengingat;
  Timer? timerPengingat;
  int permintaanPengingat = 0;

  @override
  void initState() {
    super.initState();
    pengingat = loadPengingat();
    loadLayanan();
  }

  @override
  void didUpdateWidget(covariant HomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revisiPengingat != widget.revisiPengingat) {
      pengingat = loadPengingat();
    }
  }

  @override
  void dispose() {
    timerPengingat?.cancel();
    super.dispose();
  }

  // Memuat pengingat lalu memasang timer agar kartu pengingat hilang tepat saat kunjungan dimulai.
  Future<Reservasi?> loadPengingat() async {
    timerPengingat?.cancel();
    final permintaan = ++permintaanPengingat;
    final hasil = await widget.api.loadPengingat();
    if (mounted && permintaan == permintaanPengingat && hasil != null) {
      final jeda = jedaPembaruanJadwal(hasil.slot.mulai, DateTime.now());
      timerPengingat = Timer(jeda, perbaruiPengingat);
    }
    return hasil;
  }

  void perbaruiPengingat() {
    setState(() {
      pengingat = loadPengingat();
    });
  }

  Future<void> muatUlangBeranda() async {
    perbaruiPengingat();
    await loadLayanan();
  }

  Future<void> bukaPengingat(Reservasi reservasi) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DetailReservasiPage(api: widget.api, id: reservasi.id),
      ),
    );
    if (mounted) perbaruiPengingat();
  }

  // Memuat daftar layanan dari Supabase, dengan status memuat dan gagal seperti pada Pertemuan 11.
  Future<void> loadLayanan() async {
    if (loading) return;
    setState(() {
      loading = true;
      gagal = false;
    });
    try {
      final hasil = await widget.api.loadLayanan();
      if (mounted) setState(() => layanan = hasil);
    } catch (_) {
      if (mounted) setState(() => gagal = true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  // Membuka halaman detail layanan, lalu memuat ulang Beranda saat kembali.
  Future<void> bukaDetail(Layanan item) async {
    FocusScope.of(context).unfocus();
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DetailPage(
          api: widget.api,
          layanan: item,
          email: widget.email,
          onKeranjangBerubah: widget.onKeranjangBerubah,
        ),
      ),
    );
    if (mounted) await muatUlangBeranda();
  }

  // Satu kartu layanan berisi foto, nama, durasi, dan harga.
  Widget kartuLayanan(Layanan item) {
    final tema = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => bukaDetail(item),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: FotoDentEasy(
                  item.gambar,
                  width: 76,
                  height: 76,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox(
                    width: 76,
                    height: 76,
                    child: Icon(Icons.medical_services_outlined),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.nama, style: tema.textTheme.titleMedium),
                    const SizedBox(height: 3),
                    Text(
                      '${item.durasi} menit',
                      style: tema.textTheme.bodyMedium?.copyWith(
                        color: tema.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      formattingHarga(item.harga),
                      style: TextStyle(
                        color: tema.colorScheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right, color: tema.colorScheme.outline),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Menyaring layanan berdasarkan kata di kolom cari.
    final hasil = layanan.where(
      (item) => item.nama.toLowerCase().contains(pencarian),
    );
    final tema = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            SimbolDentEasy(ukuran: 34),
            SizedBox(width: 10),
            Flexible(child: Text('DentEasy', overflow: TextOverflow.ellipsis)),
          ],
        ),
        actions: [
          if (widget.lonceng != null) widget.lonceng!,
          IconButton(
            tooltip: 'Muat ulang Beranda',
            onPressed: loading ? null : muatUlangBeranda,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: muatUlangBeranda,
          child: DaftarHalaman(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: const LinearGradient(
                    colors: [Color(0xFF102F56), Color(0xFF1955A1)],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Klinik Gigi Sehat',
                      style: TextStyle(
                        color: Color(0xFFCDDEFF),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Pilih perawatan gigi',
                      style: tema.textTheme.headlineSmall?.copyWith(
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              // Kartu pengingat. Hanya tampil jika ada kunjungan terkonfirmasi yang akan datang.
              FutureBuilder<Reservasi?>(
                future: pengingat,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const LinearProgressIndicator(
                      semanticsLabel: 'Memuat pengingat reservasi',
                    );
                  }
                  if (snapshot.hasError) {
                    return TextButton(
                      onPressed: perbaruiPengingat,
                      child: const Text('Pengingat gagal dimuat. Coba lagi'),
                    );
                  }
                  final reservasi = snapshot.data;
                  if (reservasi == null ||
                      !reservasi.mendatang(DateTime.now())) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Card(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      child: ListTile(
                        leading: const IkonDentEasy(
                          Icons.event_available_outlined,
                        ),
                        title: Text(
                          'Kunjungan berikutnya',
                          style: tema.textTheme.titleMedium,
                        ),
                        subtitle: Text(
                          '${reservasi.jadwal}\n${reservasi.dokter}',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => bukaPengingat(reservasi),
                      ),
                    ),
                  );
                },
              ),
              // Kolom cari layanan, hasilnya langsung diperbarui saat mengetik.
              TextField(
                decoration: const InputDecoration(
                  labelText: 'Cari layanan',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (teks) =>
                    setState(() => pencarian = teks.trim().toLowerCase()),
              ),
              const SizedBox(height: 24),
              Text(
                'Daftar Layanan',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              // Tampilan daftar sesuai keadaan, yaitu memuat, gagal, kosong, tidak cocok, atau daftar
              // kartu.
              if (loading)
                const LinearProgressIndicator()
              else if (gagal) ...[
                PesanPanel(
                  'Katalog gagal dimuat. Periksa koneksi lalu coba lagi.',
                  ikon: Icons.cloud_off_outlined,
                  aksi: TextButton(
                    onPressed: loadLayanan,
                    child: const Text('Coba lagi'),
                  ),
                ),
              ] else if (layanan.isEmpty)
                const PesanPanel(
                  'Belum ada layanan aktif.',
                  ikon: Icons.medical_services_outlined,
                )
              else if (hasil.isEmpty)
                const PesanPanel(
                  'Tidak ada layanan yang cocok.',
                  ikon: Icons.search_off,
                )
              else
                for (final item in hasil) kartuLayanan(item),
            ],
          ),
        ),
      ),
    );
  }
}
