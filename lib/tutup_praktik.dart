// REFERENSI
// Dokumentasi Flutter, TextInputFormatter untuk membatasi isian kolom teks.
// https://api.flutter.dev/flutter/services/TextInputFormatter-class.html

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'model_reservasi.dart';

// Halaman admin untuk menutup interval praktik seorang dokter. Reservasi yang terdampak dibatalkan setelah admin melihat pratinjau.
class TutupPraktik extends StatefulWidget {
  const TutupPraktik({super.key, required this.db, required this.dokter});
  final SupabaseClient db;
  final List<Map<String, dynamic>> dokter;
  @override
  State<TutupPraktik> createState() => _TutupPraktikState();
}

class _TutupPraktikState extends State<TutupPraktik> {
  int? id;
  DateTime hari = hariKunjungan(DateTime.now());
  final jamMulai = TextEditingController(text: '09:00');
  final jamSelesai = TextEditingController(text: '12:00');
  final alasan = TextEditingController();
  bool sibuk = false;
  String? pesan;
  String request = requestIdBaru();
  @override
  void dispose() {
    jamMulai.dispose();
    jamSelesai.dispose();
    alasan.dispose();
    super.dispose();
  }

  // Membaca teks jam seperti 0930 atau 09:30 menjadi TimeOfDay. Mengembalikan null jika tidak valid.
  TimeOfDay? bacaJam(String teks) {
    final cocok = RegExp(r'^([01][0-9]|2[0-3]):?([0-5][0-9])$')
        .firstMatch(teks);
    if (cocok == null) return null;
    return TimeOfDay(hour: int.parse(cocok[1]!), minute: int.parse(cocok[2]!));
  }

  String labelJam(TimeOfDay jam) =>
      '${duaDigit(jam.hour)}:${duaDigit(jam.minute)}';

  bool urut(TimeOfDay mulai, TimeOfDay selesai) =>
      mulai.hour * 60 + mulai.minute < selesai.hour * 60 + selesai.minute;

  // Mengubah jam WIB menjadi waktu UTC untuk dikirim ke database, yaitu dikurangi 7 jam.
  String waktu(TimeOfDay t) => DateTime.utc(
    hari.year,
    hari.month,
    hari.day,
    t.hour - 7,
    t.minute,
  ).toIso8601String();
  // Mengambil pratinjau reservasi terdampak, meminta konfirmasi admin, lalu menutup interval. Jika
  // daftar terdampak berubah, pratinjau diulang.
  Future<void> proses() async {
    final awal = bacaJam(jamMulai.text);
    final akhir = bacaJam(jamSelesai.text);
    final alasanPenutupan = alasan.text.trim();
    final requestId = request;
    if (sibuk ||
        id == null ||
        alasanPenutupan.isEmpty ||
        awal == null ||
        akhir == null ||
        !urut(awal, akhir)) {
      return;
    }
    setState(() {
      sibuk = true;
      pesan = null;
    });
    final params = {
      'p_doctor': id,
      'p_start': waktu(awal),
      'p_end': waktu(akhir),
    };
    try {
      while (mounted) {
        final rows =
            await widget.db.rpc('closure_preview', params: params) as List;
        if (!mounted) return;
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Tutup interval praktik?'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${tanggalKlinik(hari)} · ${labelJam(awal)}–${labelJam(akhir)} WIB',
                  ),
                  const SizedBox(height: 8),
                  Text(alasanPenutupan),
                  const SizedBox(height: 12),
                  if (rows.isEmpty)
                    const Text('Tidak ada reservasi terdampak.'),
                  for (final r in rows)
                    Text(
                      '${r["code"]} · ${jamWib(DateTime.parse(r["start_at"]))} · ${r["ongoing"] ? "Sedang berlangsung, tetap aktif" : "Akan dibatalkan"}',
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Kembali'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Tutup interval'),
              ),
            ],
          ),
        );
        if (ok != true) return;
        try {
          await widget.db.rpc(
            'close_doctor_interval',
            params: {
              ...params,
              'p_request': requestId,
              'p_reason': alasanPenutupan,
              'p_preview': rows,
            },
          );
        } on PostgrestException catch (e) {
          if (e.message.contains('Periksa pratinjau terbaru') && mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Daftar terdampak berubah. Periksa daftar terbaru.',
                ),
              ),
            );
            continue;
          }
          rethrow;
        }
        if (mounted) Navigator.pop(context, true);
        break;
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => pesan = e is PostgrestException
              ? e.message
              : 'Konfirmasi belum diterima. Periksa kembali pratinjau.',
        );
      }
    } finally {
      if (mounted) setState(() => sibuk = false);
    }
  }

  // Setiap isian berubah, dibuat kode permintaan baru.
  void ubahIsian(String _) => setState(() {
    request = requestIdBaru();
    pesan = null;
  });

  // Kolom isian jam yang hanya menerima angka dan titik dua.
  Widget kolomJam(
    String label,
    TextEditingController controller,
    String? kesalahan,
  ) => TextField(
    controller: controller,
    enabled: !sibuk,
    keyboardType: TextInputType.number,
    textInputAction: TextInputAction.next,
    inputFormatters: [
      FilteringTextInputFormatter.allow(RegExp(r'[0-9:]')),
      LengthLimitingTextInputFormatter(5),
    ],
    onChanged: ubahIsian,
    decoration: InputDecoration(
      labelText: label,
      hintText: 'HH:mm',
      errorText: kesalahan,
      errorMaxLines: 2,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final awal = bacaJam(jamMulai.text);
    final akhir = bacaJam(jamSelesai.text);
    final rentangValid = awal != null && akhir != null && urut(awal, akhir);
    final mulai = kolomJam(
      'Jam mulai',
      jamMulai,
      awal == null ? 'Gunakan jam 00:00–23:59' : null,
    );
    final selesai = kolomJam(
      'Jam selesai',
      jamSelesai,
      akhir == null
          ? 'Gunakan jam 00:00–23:59'
          : awal != null && !rentangValid
          ? 'Harus setelah jam mulai'
          : null,
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Tutup interval dokter')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          DropdownButtonFormField<int>(
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Dokter'),
            items: [
              for (final d in widget.dokter.where(
                (d) => d['is_active'] == true,
              ))
                DropdownMenuItem<int>(value: d['id'], child: Text(d['name'])),
            ],
            onChanged: sibuk
                ? null
                : (v) => setState(() {
                    id = v;
                    request = requestIdBaru();
                    pesan = null;
                  }),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            icon: const Icon(Icons.calendar_today_outlined),
            onPressed: sibuk
                ? null
                : () async {
                    final today = hariKunjungan(DateTime.now());
                    final day = await showDatePicker(
                      context: context,
                      initialDate: hari.isBefore(today) ? today : hari,
                      firstDate: today,
                      lastDate: today.add(const Duration(days: 30)),
                    );
                    if (day != null && mounted) {
                      setState(() {
                        hari = day;
                        request = requestIdBaru();
                        pesan = null;
                      });
                    }
                  },
            label: Text(tanggalKlinik(hari)),
          ),
          const SizedBox(height: 24),
          Text('Jam penutupan (WIB)', style: tema.textTheme.titleSmall),
          const SizedBox(height: 4),
          const Text('Ketik empat angka, misalnya 0930 untuk 09:30.'),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, ukuran) {
              if (ukuran.maxWidth < 320) {
                return Column(
                  children: [mulai, const SizedBox(height: 12), selesai],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: mulai),
                  const SizedBox(width: 12),
                  Expanded(child: selesai),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          TextField(
            controller: alasan,
            enabled: !sibuk,
            onChanged: ubahIsian,
            decoration: const InputDecoration(labelText: 'Alasan untuk pasien'),
          ),
          if (pesan != null) ...[
            const SizedBox(height: 12),
            Text(pesan!, style: TextStyle(color: tema.colorScheme.error)),
          ],
          const SizedBox(height: 24),
          if (sibuk) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 12),
          ],
          FilledButton(
            onPressed:
                sibuk ||
                    id == null ||
                    alasan.text.trim().isEmpty ||
                    !rentangValid
                ? null
                : proses,
            child: const Text('Periksa reservasi terdampak'),
          ),
        ],
      ),
    );
  }
}
