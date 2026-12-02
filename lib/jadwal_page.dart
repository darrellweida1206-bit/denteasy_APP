// REFERENSI
// UTS Moprog, file jadwal_page.dart, memilih tanggal dan jam, jam yang tidak tersedia tidak bisa dipilih, tombol lanjut aktif setelah jam dipilih.
// https://github.com/FerdinandJustin/UTS-Moprog
// Dokumentasi Flutter, showDatePicker.
// https://api.flutter.dev/flutter/material/showDatePicker.html

import 'dart:async';

import 'package:flutter/material.dart';

import 'denteasy_ui.dart';
import 'model_reservasi.dart';
import 'ringkasan_page.dart';
import 'supabase_service.dart';

// Halaman memilih dokter, tanggal, dan jam kunjungan. Perkembangan dari kalender di UTS, kini jam
// praktik dibaca dari database.
class JadwalPage extends StatefulWidget {
  const JadwalPage({
    super.key,
    required this.items,
    required this.email,
    required this.api,
    required this.onPerbaruiKeranjang,
    this.onSelesai,
  });
  final List<ItemKeranjang> items;
  final String? email;
  final SupabaseService api;
  final Future<void> Function() onPerbaruiKeranjang;
  final VoidCallback? onSelesai;
  @override
  State<JadwalPage> createState() => _JadwalPageState();
}

class _JadwalPageState extends State<JadwalPage> {
  List<Map<String, dynamic>> dokter = [];
  int? dokterId;
  DateTime? tanggal;
  Slot? dipilih;
  List<SlotJadwal> slots = [];
  bool loadingDokter = true;
  bool loadingSlot = false;
  String? errorDokter;
  String? errorSlot;
  // Penanda permintaan terbaru, supaya jawaban lama yang datang terlambat diabaikan.
  int permintaanTerakhir = 0;
  // Timer untuk menonaktifkan jam yang waktunya sudah lewat.
  Timer? kedaluwarsa;
  // Total durasi layanan dalam menit.
  int get menit => totalDurasi(widget.items);

  @override
  void initState() {
    super.initState();
    loadDokter();
  }

  @override
  void dispose() {
    kedaluwarsa?.cancel();
    super.dispose();
  }

  // Memuat dokter yang bisa menangani semua layanan terpilih.
  Future<void> loadDokter() async {
    setState(() {
      loadingDokter = true;
      errorDokter = null;
    });
    try {
      final data = await widget.api.loadDokter(widget.items);
      if (mounted) {
        setState(() {
          dokter = data;
          if (!data.any((d) => d['id'] == dokterId)) dokterId = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => errorDokter = 'Daftar dokter gagal dimuat.');
    } finally {
      if (mounted) setState(() => loadingDokter = false);
    }
  }

  // Membuka kalender pilih tanggal, boleh sampai 30 hari ke depan.
  Future<void> pilihTanggal() async {
    final wib = waktuWib(DateTime.now());
    final hariIni = DateTime(wib.year, wib.month, wib.day);
    final akhir = DateTime(wib.year, wib.month, wib.day + 30);
    var awal = tanggal ?? hariIni;
    if (awal.isBefore(hariIni) || awal.isAfter(akhir)) awal = hariIni;
    final nilai = await showDatePicker(
      context: context,
      firstDate: hariIni,
      lastDate: akhir,
      initialDate: awal,
      currentDate: hariIni,
      helpText: 'Pilih tanggal kunjungan',
    );
    if (nilai == null || !mounted) return;
    tanggal = nilai;
    await loadJadwal();
  }

  // Memuat jam praktik untuk dokter dan tanggal yang dipilih.
  Future<void> loadJadwal() async {
    // Dokter atau tanggal bisa berubah sebelum jawaban API sebelumnya tiba.
    final nomorPermintaan = ++permintaanTerakhir;
    final id = dokterId;
    final hari = tanggal;
    kedaluwarsa?.cancel();
    setState(() {
      dipilih = null;
      slots = [];
      errorSlot = null;
      loadingSlot = id != null && hari != null;
    });
    if (id == null || hari == null) return;
    try {
      final data = await widget.api.loadJadwal(id, hari, menit);
      if (!mounted || nomorPermintaan != permintaanTerakhir) return;
      setState(() => slots = data);
      jadwalkanPembaruanJam();
    } catch (_) {
      if (mounted && nomorPermintaan == permintaanTerakhir) {
        setState(() => errorSlot = 'Jadwal gagal dimuat.');
      }
    } finally {
      if (mounted && nomorPermintaan == permintaanTerakhir) {
        setState(() => loadingSlot = false);
      }
    }
  }

  // Mengatur timer ke jam berikutnya yang akan lewat, lalu menggambar ulang.
  void jadwalkanPembaruanJam() {
    final sekarang = DateTime.now();
    for (final jadwal in slots) {
      final mulai = jadwal.slot.mulai;
      if (jadwal.statusPada(sekarang) == StatusSlotJadwal.lewat) continue;
      kedaluwarsa = Timer(jedaPembaruanJadwal(mulai, sekarang), () {
        if (!mounted) return;
        setState(() {
          if (dipilih?.mulai.isAfter(DateTime.now()) == false) dipilih = null;
        });
        jadwalkanPembaruanJam();
      });
      break;
    }
  }

  // Lanjut ke ringkasan. Jika nanti pembayaran gagal karena jadwal atau layanan berubah, halaman ini
  // memuat ulang data sesuai hasilnya.
  Future<void> lanjut() async {
    final slot = dipilih;
    if (slot == null || !slot.mulai.isAfter(DateTime.now())) {
      await loadJadwal();
      return;
    }
    final pesanan = Checkout(
      items: widget.items,
      slot: slot,
      dokterId: dokterId!,
      namaDokter:
          dokter.firstWhere((d) => d['id'] == dokterId)['name'] as String,
    );
    final perbaikan = await Navigator.push<PerbaikanCheckout>(
      context,
      MaterialPageRoute(
        builder: (_) => RingkasanPage(
          pesanan: pesanan,
          email: widget.email,
          api: widget.api,
          onBerhasil: () {
            widget.onSelesai?.call();
            widget.onPerbaruiKeranjang();
          },
        ),
      ),
    );
    if (!mounted) return;
    if (perbaikan == PerbaikanCheckout.layanan) {
      widget.onPerbaruiKeranjang();
      Navigator.popUntil(context, (route) => route.isFirst);
    } else if (perbaikan == PerbaikanCheckout.jadwal) {
      await loadDokter();
      if (mounted) await loadJadwal();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final sekarang = DateTime.now();
    return Scaffold(
      appBar: AppBar(title: const Text('Pilih Jadwal')),
      body: SafeArea(
        bottom: false,
        child: DaftarHalaman(
          children: [
            Panel(
              color: tema.colorScheme.primaryContainer,
              child: Row(
                children: [
                  const Icon(Icons.schedule_outlined, color: biruDentEasy),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Estimasi durasi: $menit menit',
                      style: tema.textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Text('Dokter dan tanggal', style: tema.textTheme.titleLarge),
            const SizedBox(height: 12),
            if (loadingDokter)
              const LinearProgressIndicator()
            else if (errorDokter != null)
              PesanPanel(
                errorDokter!,
                ikon: Icons.cloud_off_outlined,
                aksi: TextButton(
                  onPressed: loadDokter,
                  child: const Text('Coba lagi'),
                ),
              )
            else if (dokter.isEmpty)
              PesanPanel(
                'Belum ada dokter yang menangani semua pilihan. Ubah layanan atau buat kunjungan terpisah.',
                aksi: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Ubah pilihan'),
                ),
                ikon: Icons.person_search_outlined,
              )
            else
              // Pilihan dokter.
              DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: dokterId,
                decoration: const InputDecoration(
                  labelText: 'Dokter untuk kunjungan ini',
                ),
                items: [
                  for (final d in dokter)
                    DropdownMenuItem<int>(
                      value: d['id'] as int,
                      child: Text(
                        d['name'] as String,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (id) {
                  dokterId = id;
                  loadJadwal();
                },
              ),
            const SizedBox(height: 12),
            // Tombol untuk memilih tanggal.
            OutlinedButton.icon(
              onPressed: pilihTanggal,
              icon: const Icon(Icons.calendar_month_outlined),
              label: Text(
                tanggal == null ? 'Pilih tanggal' : tanggalKlinik(tanggal!),
              ),
            ),
            const SizedBox(height: 24),
            if (dokterId != null && tanggal != null) ...[
              Text('Jam kunjungan (WIB)', style: tema.textTheme.titleLarge),
              const SizedBox(height: 10),
              if (loadingSlot) ...[
                const Text('Memuat jam praktik…'),
                const LinearProgressIndicator(),
              ] else if (errorSlot != null)
                PesanPanel(
                  errorSlot!,
                  ikon: Icons.cloud_off_outlined,
                  aksi: TextButton(
                    onPressed: loadJadwal,
                    child: const Text('Muat ulang jam'),
                  ),
                )
              else ...[
                if (slots.isEmpty)
                  PesanPanel(
                    'Tidak ada slot untuk $menit menit. Coba tanggal atau dokter lain. Untuk beberapa layanan, kamu juga bisa membuat dua kunjungan.',
                    ikon: Icons.event_busy_outlined,
                  )
                else ...[
                  // Kotak jam yang bisa dipilih.
                  KisiJam(
                    jadwal: slots,
                    dipilih: dipilih,
                    onPilih: (jam) => setState(() => dipilih = jam),
                  ),
                  if (!slots.any(
                    (j) => j.statusPada(sekarang) == StatusSlotJadwal.tersedia,
                  )) ...[
                    const SizedBox(height: 12),
                    const Text(
                      'Tidak ada jam yang bisa dipilih. Coba tanggal atau dokter lain.',
                    ),
                  ],
                ],
                if (dipilih != null) Text(dipilih!.rentang),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: loadJadwal,
                    child: const Text('Perbarui ketersediaan'),
                  ),
                ),
              ],
            ] else
              Text(
                'Pilih dokter dan tanggal untuk melihat jadwal.',
                style: TextStyle(color: tema.colorScheme.onSurfaceVariant),
              ),
          ],
        ),
      ),
      // Tombol lanjut baru aktif setelah jam dipilih.
      bottomNavigationBar: AreaTindakan(
        child: SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: dipilih == null ? null : lanjut,
            child: const Text('Lihat ringkasan'),
          ),
        ),
      ),
    );
  }
}

/// Deretan jam untuk reservasi dan perubahan jadwal.
class KisiJam extends StatelessWidget {
  const KisiJam({
    super.key,
    required this.jadwal,
    required this.dipilih,
    this.onPilih,
  });
  final List<SlotJadwal> jadwal;
  final Slot? dipilih;
  final ValueChanged<Slot>? onPilih;
  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final sekarang = DateTime.now();
    return LayoutBuilder(
      builder: (context, ukuran) {
        const jarak = 10.0;
        // Jumlah kolom jam menyesuaikan lebar layar.
        final kolom = switch (ukuran.maxWidth) {
          >= 520 => 4,
          >= 270 => 3,
          >= 160 => 2,
          _ => 1,
        };
        final lebar = (ukuran.maxWidth - (kolom - 1) * jarak) / kolom;
        final sekarangAktif = jadwal
            .where((s) => s.status == StatusSlotJadwal.saatIni)
            .firstOrNull;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (sekarangAktif != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Jadwal saat ini · ${jamWib(sekarangAktif.slot.mulai)} WIB',
                  style: tema.textTheme.labelLarge,
                ),
              ),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: jarak,
              runSpacing: 8,
              children: [
                for (final pilihan in jadwal)
                  SizedBox(
                    width: lebar,
                    child: chipJam(tema, pilihan, sekarang),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  // Satu kotak jam. Jam yang tidak tersedia tidak bisa dipilih dan teksnya dicoret, seperti pada UTS.
  Widget chipJam(ThemeData tema, SlotJadwal jadwal, DateTime sekarang) {
    final slot = jadwal.slot;
    final jam = jamWib(slot.mulai);
    final keterangan = switch (jadwal.statusPada(sekarang)) {
      StatusSlotJadwal.tersedia => null,
      StatusSlotJadwal.tidakTersedia => 'Tidak tersedia',
      StatusSlotJadwal.lewat => 'Sudah lewat',
      StatusSlotJadwal.saatIni => 'Jadwal saat ini',
    };
    final tersedia = keterangan == null;
    return ChoiceChip(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      showCheckmark: false,
      disabledColor: jadwal.status == StatusSlotJadwal.saatIni
          ? tema.colorScheme.primaryContainer
          : tema.colorScheme.surfaceContainerHighest,
      label: Align(
        heightFactor: 1,
        child: Text(
          jam,
          semanticsLabel: tersedia ? null : '$jam, $keterangan',
          textAlign: TextAlign.center,
          style: tersedia
              ? null
              : TextStyle(
                  color: tema.colorScheme.onSurfaceVariant,
                  decoration: jadwal.status == StatusSlotJadwal.saatIni
                      ? TextDecoration.none
                      : TextDecoration.lineThrough,
                ),
        ),
      ),
      selected: tersedia && dipilih?.mulai == slot.mulai,
      onSelected: tersedia && onPilih != null ? (_) => onPilih!(slot) : null,
    );
  }
}
