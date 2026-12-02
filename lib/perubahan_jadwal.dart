// REFERENSI
// UTS Moprog, file jadwal_page.dart, memilih tanggal dan jam kunjungan.
// https://github.com/FerdinandJustin/UTS-Moprog

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'jadwal_page.dart';
import 'denteasy_ui.dart';
import 'model_reservasi.dart';

// Halaman memilih jadwal pengganti. Pasien memindahkan jadwal langsung, sedangkan admin hanya mengirim
// usulan yang menunggu persetujuan pasien.
class PilihPengganti extends StatefulWidget {
  const PilihPengganti({
    super.key,
    required this.db,
    required this.kunjungan,
    required this.items,
    this.admin = false,
    this.sesudahReservasi,
  });
  final SupabaseClient db;
  final Reservasi kunjungan;
  final List<Map<String, dynamic>> items;
  final bool admin;
  final VoidCallback? sesudahReservasi;
  @override
  State<PilihPengganti> createState() => _PilihPenggantiState();
}

class _PilihPenggantiState extends State<PilihPengganti> {
  late DateTime tanggal = tanggalAwal();
  List<Map<String, dynamic>> jamHari = [];
  bool memuat = true, gagalMuat = false;
  List<Map<String, dynamic>> daftarDokter = [];
  int? dokter;
  Slot? dipilih;
  int permintaan = 0;

  // Tanggal awal kalender, yaitu tanggal kunjungan lama jika masih dalam 30 hari ke depan.
  DateTime tanggalAwal() {
    final sekarang = hariKunjungan(DateTime.now());
    final lama = hariKunjungan(widget.kunjungan.slot.mulai);
    return lama.isBefore(sekarang) ||
            lama.isAfter(sekarang.add(const Duration(days: 30)))
        ? sekarang
        : lama;
  }

  final alasan = TextEditingController();
  bool sibuk = false;
  String? pesan;
  String? kunciPilihan;
  String request = requestIdBaru();
  @override
  void initState() {
    super.initState();
    refresh();
  }

  // Memuat dokter dan jam praktik pada tanggal terpilih lewat fungsi database visit_change_day.
  Future<void> refresh() async {
    final nomor = ++permintaan;
    setState(() {
      dipilih = null;
      memuat = true;
      gagalMuat = false;
      jamHari = [];
    });
    try {
      final data = await widget.db.rpc(
        'visit_change_day',
        params: {'p_id': widget.kunjungan.id, 'p_date': tanggalApi(tanggal)},
      );
      if (!mounted || nomor != permintaan) return;
      final pilihan = (data['doctors'] as List).cast<Map<String, dynamic>>();
      setState(() {
        daftarDokter = pilihan;
        if (!pilihan.any((d) => d['id'] == dokter)) {
          dokter = pilihan.firstOrNull?['id'];
        }
        jamHari = (data['slots'] as List).cast<Map<String, dynamic>>();
        memuat = false;
      });
    } catch (_) {
      if (mounted && nomor == permintaan) {
        setState(() {
          memuat = false;
          gagalMuat = true;
        });
      }
    }
  }

  @override
  void dispose() {
    alasan.dispose();
    super.dispose();
  }

  Future<void> pilihTanggal() async {
    final hari = hariKunjungan(DateTime.now());
    final nilai = await showDatePicker(
      context: context,
      initialDate: tanggal.isBefore(hari) ? hari : tanggal,
      firstDate: hari,
      lastDate: hari.add(const Duration(days: 30)),
    );
    if (nilai != null && mounted && !DateUtils.isSameDay(tanggal, nilai)) {
      tanggal = nilai;
      refresh();
    }
  }

  // Menampilkan perbandingan jadwal lama dan baru, lalu mengirim perubahan setelah dikonfirmasi.
  Future<void> pilih(Map<String, dynamic> row) async {
    if (sibuk) return;
    final reservasi = widget.kunjungan;
    final slot = Slot.fromJson(row);
    final waktu = '${tanggalKlinik(waktuWib(slot.mulai))} · ${slot.rentang}';
    final aturan = widget.admin
        ? '\n\nJadwal lama tetap berlaku sampai pasien setuju.'
        : reservasi.ubahMandiriTerpakai == false
        ? '\n\nKamu bisa mengubah jadwal mandiri satu kali per reservasi.'
        : '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(
          widget.admin ? 'Ajukan perubahan jadwal?' : 'Pindahkan kunjungan?',
        ),
        content: Text(
          'Sebelumnya\n${reservasi.dokter} · ${reservasi.jadwal}\n\nPilihan Anda\n${row["doctor_name"]} · $waktu$aturan',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Kembali'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(widget.admin ? 'Kirim usulan' : 'Ubah jadwal'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      sibuk = true;
      pesan = null;
    });
    try {
      final pilihan =
          '${row["doctor_id"]}/${row["start_at"]}/${alasan.text.trim()}';
      // Kode permintaan hanya diganti jika pilihan berubah, supaya pengulangan pilihan yang sama tidak
      // membuat perubahan ganda.
      if (pilihan != kunciPilihan) {
        request = requestIdBaru();
        kunciPilihan = pilihan;
      }
      // Pasien memakai fungsi move_visit, admin memakai propose_visit_move.
      await widget.db.rpc(
        widget.admin ? 'propose_visit_move' : 'move_visit',
        params: {
          'p_id': reservasi.id,
          'p_request': request,
          'p_version': reservasi.versi,
          'p_doctor': row['doctor_id'],
          'p_start': row['start_at'],
          'p_reason': widget.admin ? alasan.text.trim() : null,
        },
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.admin
                  ? 'Usulan terkirim. Menunggu jawaban pasien.'
                  : 'Jadwal kunjungan diperbarui.',
            ),
          ),
        );
      }
      widget.sesudahReservasi?.call();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          pesan = e is PostgrestException && e.code == 'P0001' ? e.message : 'Konfirmasi belum diterima. Periksa detail atau ulangi pilihan yang sama.';
        });
        if (e is PostgrestException && e.code == 'P0001') refresh();
      }
    } finally {
      if (mounted) setState(() => sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.admin ? 'Ajukan perubahan jadwal' : 'Ubah jadwal'),
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          widget.kunjungan.dokter,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text(widget.kunjungan.jadwal),
        Text(widget.items.map((i) => i['service_name']).join(', ')),
        const SizedBox(height: 16),
        if (widget.admin)
          TextField(
            controller: alasan,
            maxLength: 500,
            enabled: !sibuk,
            decoration: const InputDecoration(
              labelText: 'Alasan perubahan (opsional)',
            ),
          ),
        const SizedBox(height: 12),
        if (daftarDokter.isNotEmpty)
          DropdownButtonFormField<int>(
            key: ValueKey(dokter),
            initialValue: dokter,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Dokter'),
            items: [
              for (final d in daftarDokter)
                DropdownMenuItem<int>(
                  value: d['id'],
                  child: Text(d['name'], overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: sibuk
                ? null
                : (id) => setState(() {
                    dokter = id;
                    dipilih = null;
                  }),
          ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: sibuk ? null : pilihTanggal,
          icon: const Icon(Icons.calendar_month_outlined),
          label: Text(tanggalKlinik(tanggal)),
        ),
        const SizedBox(height: 20),
        Text(
          'Jam praktik (WIB)',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (pesan != null)
          Text(
            pesan!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        kisiHari(),
      ],
    ),
    bottomNavigationBar: AreaTindakan(
      child: FilledButton(
        onPressed: sibuk || dipilih == null ? null : tinjau,
        child: Text(sibuk ? 'Sedang menyimpan…' : 'Tinjau pilihan'),
      ),
    ),
  );
  // Menampilkan jam praktik dokter terpilih dengan komponen KisiJam dari halaman jadwal.
  Widget kisiHari() {
    if (memuat) {
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Text('Memuat jam praktik…'), LinearProgressIndicator()],
      );
    }
    if (gagalMuat) {
      return PesanPanel(
        'Jadwal gagal dimuat.',
        ikon: Icons.cloud_off_outlined,
        aksi: TextButton(onPressed: refresh, child: const Text('Coba lagi')),
      );
    }
    if (daftarDokter.isEmpty) {
      return const Text('Dokter untuk layanan ini tidak tersedia.');
    }
    final slots = jamHari
        .where((r) => r['doctor_id'] == dokter)
        .map(SlotJadwal.fromJson)
        .toList();
    if (slots.isEmpty) {
      return const Text(
        'Tidak ada jam praktik untuk durasi layanan ini pada tanggal tersebut.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KisiJam(
          jadwal: slots,
          dipilih: dipilih,
          onPilih: sibuk ? null : (s) => setState(() => dipilih = s),
        ),
        if (!slots.any(
          (s) => s.statusPada(DateTime.now()) == StatusSlotJadwal.tersedia,
        ))
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text(
              'Semua jam pada tanggal ini tidak tersedia. Coba tanggal atau dokter lain.',
            ),
          ),
      ],
    );
  }

  // Memeriksa jam yang dipilih lalu membuka dialog konfirmasi.
  void tinjau() {
    final slot = dipilih;
    if (slot == null || !slot.mulai.isAfter(DateTime.now())) {
      refresh();
      return;
    }
    final nama = daftarDokter.firstWhere((d) => d['id'] == dokter)['name'];
    pilih({
      'doctor_id': dokter,
      'doctor_name': nama,
      'start_at': slot.mulai.toUtc().toIso8601String(),
      'end_at': slot.selesai.toUtc().toIso8601String(),
    });
  }
}
