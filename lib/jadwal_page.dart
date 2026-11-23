import 'dart:async';

import 'package:flutter/material.dart';

import 'denteasy_ui.dart';

import 'checkout.dart';
import 'data.dart';
import 'ringkasan_page.dart';
import 'supabase_service.dart';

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
  List<Slot> slots = [];
  bool loadingDokter = true;
  bool loadingSlot = false;
  String? errorDokter;
  String? errorSlot;
  int permintaan = 0;
  Timer? kedaluwarsa;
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

  Future<void> loadJadwal() async {
    final nomor = ++permintaan;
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
      if (!mounted || nomor != permintaan) return;
      final sekarang = DateTime.now();
      final aktif = data.where((s) => s.mulai.isAfter(sekarang)).toList();
      setState(() => slots = aktif);
      if (aktif.isNotEmpty) {
        kedaluwarsa = Timer(aktif.first.mulai.difference(sekarang), loadJadwal);
      }
    } catch (_) {
      if (mounted && nomor == permintaan) {
        setState(() => errorSlot = 'Jam tersedia gagal dimuat.');
      }
    } finally {
      if (mounted && nomor == permintaan) setState(() => loadingSlot = false);
    }
  }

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
              if (loadingSlot)
                const LinearProgressIndicator()
              else if (errorSlot != null)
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
                else
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      for (final s in slots)
                        ChoiceChip(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          label: Text(jamWib(s.mulai)),
                          selected: dipilih == s,
                          onSelected: (_) => setState(() => dipilih = s),
                        ),
                    ],
                  ),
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
                'Pilih dokter dan tanggal untuk melihat jam yang tersedia.',
                style: TextStyle(color: tema.colorScheme.onSurfaceVariant),
              ),
          ],
        ),
      ),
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
