// REFERENSI
// UTS Moprog, file keranjang_page.dart, daftar kartu yang dibuat berulang.
// https://github.com/FerdinandJustin/UTS-Moprog
// UTS Moprog, file ringkasan_page.dart, rincian layanan dan add-on beserta total.
// Praktikum Pertemuan 11, file main.dart dan detail_page.dart, daftar yang membuka halaman detail.
// Dokumentasi Supabase Dart, membaca data berelasi dengan select.
// https://supabase.com/docs/reference/dart/select

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'bantuan_page.dart';
import 'perubahan_jadwal.dart';
import 'usulan_jadwal.dart';
import 'notifikasi.dart';
import 'denteasy_ui.dart';
import 'model_reservasi.dart';
import 'supabase_service.dart';

// Halaman daftar reservasi pasien, dibagi menjadi Mendatang dan Riwayat per hari.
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

  // Memuat semua reservasi milik pasien.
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

  // Mengatur timer ke saat status reservasi berikutnya berubah, supaya label ikut berubah tanpa memuat
  // ulang.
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
    timer = Timer(jedaPembaruanJadwal(berikutnya, sekarang), () {
      setState(() {});
      jadwalkanStatus();
    });
  }

  // Membuka detail reservasi lalu memuat ulang daftar saat kembali.
  Future<void> bukaDetail(Reservasi reservasi) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DetailReservasiPage(api: widget.api, id: reservasi.id),
      ),
    );
    if (mounted) await loadRiwayat();
  }

  // Satu kartu reservasi. Warna dan ikonnya mengikuti status.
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
    // Reservasi yang sudah lewat dikelompokkan per hari, yang terbaru di atas.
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

// Halaman detail satu reservasi, dengan pilihan ubah jadwal, jawab usulan jadwal, dan batalkan.
class DetailReservasiPage extends StatefulWidget {
  const DetailReservasiPage({
    super.key,
    required this.api,
    required this.id,
    this.asalUsulan,
  });
  final String? asalUsulan;

  final SupabaseService api;
  final String id;

  @override
  State<DetailReservasiPage> createState() => _DetailReservasiPageState();
}

class _DetailReservasiPageState extends State<DetailReservasiPage>
    with DetailJadwalAktif<DetailReservasiPage> {
  @override
  String get idKunjungan => widget.id;
  @override
  void perbaruiKunjungan() => setState(() {
    rincian = loadDetail();
  });
  late Future<RincianReservasi?> rincian;
  int permintaanRincian = 0;
  bool sedangBatal = false;
  String? pesan;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    rincian = loadDetail();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  // Memuat detail reservasi lalu menjadwalkan pembaruan status.
  Future<RincianReservasi?> loadDetail() async {
    final permintaan = ++permintaanRincian;
    timer?.cancel();
    final hasil = await widget.api.loadRincianReservasi(widget.id);
    if (mounted && permintaan == permintaanRincian && hasil != null) {
      jadwalkanStatus(hasil.reservasi);
    }
    return hasil;
  }

  void jadwalkanStatus(Reservasi data) {
    final sekarang = DateTime.now();
    final berikutnya = data.perubahanStatusBerikutnya(sekarang);
    if (berikutnya == null) return;
    timer = Timer(jedaPembaruanJadwal(berikutnya, sekarang), () {
      setState(() {});
      jadwalkanStatus(data);
    });
  }

  // Menampilkan dialog konfirmasi lalu membatalkan reservasi. Pesan error dari database ditampilkan jika
  // ditolak.
  Future<void> konfirmasiPembatalan(Reservasi data) async {
    if (sedangBatal || !data.dapatBatal(DateTime.now())) {
      return;
    }
    final setuju = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Batalkan reservasi?'),
        content: Text(
          '${data.kode}\n${data.jadwal}\n\n'
          'Slot akan dilepas. Deposit ini merupakan simulasi akademik.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Pertahankan'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            child: const Text('Ya, batalkan'),
          ),
        ],
      ),
    );
    if (setuju != true || !mounted || sedangBatal) return;
    setState(() {
      sedangBatal = true;
      pesan = null;
    });
    String hasil;
    try {
      await widget.api.batalkanReservasi(widget.id, data.versi);
      hasil = 'Reservasi dibatalkan dan slot dilepas.';
    } on PostgrestException catch (error) {
      hasil = error.code == 'P0001'
          ? error.message
          : 'Konfirmasi pembatalan belum diterima. Periksa status terbaru.';
    } catch (_) {
      hasil = 'Konfirmasi pembatalan belum diterima. Periksa status terbaru.';
    }
    if (!mounted) return;
    setState(() {
      pesan = hasil;
      rincian = loadDetail();
      sedangBatal = false;
    });
  }

  // Isi halaman detail, yaitu status, usulan jadwal, rincian layanan, biaya, dan tombol aksi.
  Widget isi(RincianReservasi detail) {
    final data = detail.reservasi;
    final sekarang = DateTime.now();
    final tema = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          color: data.status == 'no_show'
              ? latarTidakHadir
              : data.mendatang(sekarang)
              ? tema.colorScheme.primaryContainer
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                data.labelStatus(sekarang),
                style: tema.textTheme.titleMedium?.copyWith(
                  color: switch (data.status) {
                    'cancelled' => tema.colorScheme.error,
                    'no_show' => warnaTidakHadir,
                    _ => tema.colorScheme.primary,
                  },
                ),
              ),
              const SizedBox(height: 12),
              const Text('Kode booking'),
              SelectableText(data.kode, style: tema.textTheme.titleLarge),
              const SizedBox(height: 12),
              Text(data.dokter, style: tema.textTheme.titleMedium),
              Text(data.jadwal),
            ],
          ),
        ),
        if (data.versi != null)
          PanelRiwayatPindah(db: widget.api.supabase, reservasi: data),
        if (data.versi != null)
          PanelUsulanJadwal(
            asalUsulan: widget.asalUsulan,
            db: widget.api.supabase,
            reservasi: data,
            sesudahJawab: () {
              widget.api.sesudahReservasi?.call();
              setState(() {
                rincian = loadDetail();
              });
            },
          ),
        const SizedBox(height: 24),
        Text('Layanan dan add-on', style: tema.textTheme.titleLarge),
        const SizedBox(height: 10),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (detail.items.isEmpty)
                const Text('Rincian layanan belum tersedia.'),
              for (final (indeks, item) in detail.items.indexed) ...[
                if (indeks > 0) const Divider(height: 24),
                Text(
                  item['service_name'] as String,
                  style: tema.textTheme.titleMedium,
                ),
                Text(
                  '${item['duration_minutes']} menit · ${formattingHarga(item['unit_price'] as int)}',
                ),
                for (final addon in item['reservation_item_addons'] as List)
                  Text(
                    '${addon['addon_name']} · ${formattingHarga(addon['price'] as int)}',
                  ),
                const SizedBox(height: 4),
                Text('Subtotal ${formattingHarga(item['line_total'] as int)}'),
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
                'Total ${formattingHarga(data.total)}',
                style: tema.textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              if (detail.metode != null)
                Text('Metode simulasi · ${detail.metode}'),
              Text('Deposit simulasi · ${formattingHarga(data.deposit)}'),
              Text('Estimasi sisa bayar · ${formattingHarga(data.sisaBayar)}'),
            ],
          ),
        ),
        if (data.versi != null &&
            data.dapatBatal(sekarang) &&
            data.ubahMandiriTerpakai != true) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: sedangBatal
                ? null
                : () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PilihPengganti(
                          db: widget.api.supabase,
                          kunjungan: data,
                          items: detail.items,
                          sesudahReservasi: widget.api.sesudahReservasi,
                        ),
                      ),
                    );
                    if (mounted) {
                      setState(() {
                        rincian = loadDetail();
                      });
                    }
                  },
            icon: const Icon(Icons.edit_calendar),
            label: const Text('Ubah jadwal'),
          ),
        ],
        if (data.alasan != null)
          Text('Alasan pembatalan klinik · ${data.alasan}'),
        if (data.mendatang(sekarang)) Text(data.slot.aturanBatal),
        if (data.mendatang(sekarang) && data.ubahMandiriTerpakai == true) ...[
          const SizedBox(height: 12),
          const Text('Jatah ubah jadwal mandiri sudah digunakan.'),
        ],
        if (data.mendatang(sekarang) &&
            (!data.dapatBatal(sekarang) || data.ubahMandiriTerpakai == true))
          TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const BantuanPage(terkaitReservasi: true),
              ),
            ),
            child: const Text('Hubungi klinik via WhatsApp'),
          ),
        if (sedangBatal) ...[
          const SizedBox(height: 16),
          const LinearProgressIndicator(),
        ] else if (data.dapatBatal(sekarang)) ...[
          const SizedBox(height: 20),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: tema.colorScheme.error,
            ),
            onPressed: () => konfirmasiPembatalan(data),
            child: const Text('Batalkan reservasi'),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !sedangBatal,
      child: Scaffold(
        appBar: AppBar(title: const Text('Detail reservasi')),
        body: SafeArea(
          child: FutureBuilder<RincianReservasi?>(
            future: rincian,
            builder: (context, snapshot) {
              final detail = snapshot.data;
              return DaftarHalaman(
                children: [
                  if (pesan != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(pesan!),
                    ),
                  if (snapshot.connectionState == ConnectionState.waiting)
                    const LinearProgressIndicator()
                  else if (snapshot.hasError || detail == null) ...[
                    Text(
                      snapshot.hasError
                          ? 'Detail gagal dimuat. Periksa koneksi lalu coba lagi.'
                          : 'Reservasi ini tidak tersedia.',
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        rincian = loadDetail();
                      }),
                      child: const Text('Coba lagi'),
                    ),
                  ] else
                    isi(detail),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
