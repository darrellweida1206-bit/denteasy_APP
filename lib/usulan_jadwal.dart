// REFERENSI
// Dokumentasi Flutter, FutureBuilder.
// https://api.flutter.dev/flutter/widgets/FutureBuilder-class.html
// Dokumentasi Supabase Dart, memanggil fungsi database dengan rpc.
// https://supabase.com/docs/reference/dart/rpc

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'denteasy_ui.dart';
import 'model_reservasi.dart';

// Panel usulan perubahan jadwal dari klinik. Pasien bisa menyetujui atau menolak, admin hanya melihat statusnya.
class PanelUsulanJadwal extends StatefulWidget {
  const PanelUsulanJadwal({
    super.key,
    required this.db,
    required this.reservasi,
    this.admin = false,
    this.asalUsulan,
    this.sesudahJawab,
  });
  final SupabaseClient db;
  final Reservasi reservasi;
  final bool admin;
  final String? asalUsulan;
  final VoidCallback? sesudahJawab;

  @override
  State<PanelUsulanJadwal> createState() => _PanelUsulanJadwalState();
}

class _PanelUsulanJadwalState extends State<PanelUsulanJadwal> {
  late Future<Map<String, dynamic>?> usulan = muat();
  bool sibuk = false;
  String? pesan;

  // Mengambil usulan terakhir lewat fungsi database latest_visit_proposal.
  Future<Map<String, dynamic>?> muat() async {
    try {
      final row = await widget.db.rpc(
        'latest_visit_proposal',
        params: {'p_id': widget.reservasi.id},
      );
      return row == null ? null : Map<String, dynamic>.from(row);
    } on PostgrestException catch (e) {
      // Older demo databases do not have proposal history yet.
      if (e.code == 'PGRST202') return null;
      rethrow;
    }
  }

  void refresh() {
    setState(() {
      usulan = muat();
    });
  }

  // Mengirim jawaban pasien lalu menampilkan pesan sesuai hasil dari database.
  Future<void> jawab(String id, bool setuju) async {
    if (sibuk) return;
    setState(() {
      sibuk = true;
      pesan = null;
    });
    bool pindah = false;
    try {
      final hasil = await widget.db.rpc(
        'respond_visit_proposal',
        params: {'p_proposal': id, 'p_accept': setuju},
      );
      if (!mounted) return;
      setState(() {
        pesan = switch (hasil) {
          'accepted' => 'Perubahan disetujui. Jadwal Anda sudah diperbarui.',
          'declined' => 'Usulan ditolak. Jadwal tetap sama.',
          'unavailable' => 'Jam usulan sudah tidak tersedia. Periksa jadwal Anda. Klinik dapat mengirim usulan lain.',
          'expired' => 'Usulan sudah kedaluwarsa.',
          _ => 'Usulan sudah diperbarui. Periksa informasi reservasi terbaru.',
        };
        pindah = hasil == 'accepted';
      });
    } catch (_) {
      if (mounted) {
        setState(() => pesan = 'Jawaban belum dapat dikonfirmasi. Coba lagi.');
      }
    } finally {
      if (mounted) {
        setState(() => sibuk = false);
        refresh();
        if (pindah) widget.sesudahJawab?.call();
      }
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: usulan,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return TextButton(
          onPressed: refresh,
          child: const Text('Usulan gagal dimuat. Coba lagi.'),
        );
      }
      final row = snapshot.data;
      if (row == null) return const SizedBox.shrink();
      final slot = Slot.fromJson(row);
      final mulai = DateTime.parse(row['expires_at']);
      final status =
          row['status'] == 'pending' && !mulai.isAfter(DateTime.now())
          ? 'expired'
          : row['status'];
      // Teks status usulan.
      final label = switch (status) {
        'pending' => 'Menunggu persetujuan pasien',
        'accepted' => 'Disetujui',
        'declined' => 'Ditolak',
        'expired' => 'Kedaluwarsa',
        'unavailable' => 'Jam sudah tidak tersedia',
        _ => 'Usulan diganti atau jadwal berubah',
      };
      final aktif =
          status == 'pending' && widget.reservasi.status == 'confirmed';
      final tema = Theme.of(context);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Usulan perubahan jadwal',
                      style: tema.textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Perbarui usulan',
                    onPressed: sibuk ? null : refresh,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              if (widget.asalUsulan != null && widget.asalUsulan != row['id'])
                const Text(
                  'Usulan dari notifikasi ini sudah diganti. Berikut usulan terakhir.',
                ),
              Text(
                label,
                style: TextStyle(
                  color: status == 'declined'
                      ? tema.colorScheme.error
                      : tema.colorScheme.primary,
                ),
              ),
              const SizedBox(height: 8),
              if (aktif) ...[
                const Text('Jadwal yang masih berlaku'),
                Text('${widget.reservasi.dokter} · ${widget.reservasi.jadwal}'),
                const SizedBox(height: 8),
              ],
              const Text('Jadwal yang diusulkan'),
              Text(
                '${row["doctor_name"]} · ${tanggalKlinik(waktuWib(slot.mulai))} · ${slot.rentang}',
              ),
              if ((row['reason'] as String?)?.trim().isNotEmpty ?? false)
                Text('Alasan klinik · ${row["reason"]}'),
              if (aktif)
                Text(
                  'Batas jawaban · ${tanggalKlinik(waktuWib(mulai))} ${jamWib(mulai)} WIB',
                ),
              if (pesan != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(pesan!),
                ),
              if (aktif && !widget.admin) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      onPressed: sibuk ? null : () => jawab(row['id'], true),
                      child: const Text('Setujui jadwal'),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: tema.colorScheme.error,
                      ),
                      onPressed: sibuk ? null : () => jawab(row['id'], false),
                      child: const Text('Tolak usulan'),
                    ),
                  ],
                ),
              ],
              if (sibuk) const Text('Sedang menyimpan…'),
            ],
          ),
        ),
      );
    },
  );
}

// Panel perubahan jadwal terakhir, yaitu jadwal sebelumnya dan jadwal terbaru.
class PanelRiwayatPindah extends StatefulWidget {
  const PanelRiwayatPindah({
    super.key,
    required this.db,
    required this.reservasi,
  });
  final SupabaseClient db;
  final Reservasi reservasi;
  @override
  State<PanelRiwayatPindah> createState() => _PanelRiwayatPindahState();
}

class _PanelRiwayatPindahState extends State<PanelRiwayatPindah> {
  late Future<Map<String, dynamic>?> data = muat();
  Future<Map<String, dynamic>?> muat() async {
    if ((widget.reservasi.versi ?? 0) == 0) return null;
    final hasil = await widget.db.rpc(
      'latest_visit_move',
      params: {'p_id': widget.reservasi.id},
    );
    return hasil == null ? null : Map<String, dynamic>.from(hasil);
  }

  @override
  void didUpdateWidget(PanelRiwayatPindah oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reservasi.id != widget.reservasi.id ||
        oldWidget.reservasi.versi != widget.reservasi.versi) {
      data = muat();
    }
  }

  // Menyusun teks jadwal lama atau baru, dengan nama dokter jika dokternya ikut berganti.
  String jadwal(Map<String, dynamic> row, String sisi) {
    final slot = Slot(
      DateTime.parse(row['${sisi}_start']),
      DateTime.parse(row['${sisi}_end']),
    );
    final nama = row['doctor_changed'] == true
        ? ' · ${row['${sisi}_doctor']}'
        : '';
    return '${tanggalKlinik(waktuWib(slot.mulai))} · ${slot.rentang}$nama';
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: data,
    builder: (c, s) {
      if (s.hasError) {
        return TextButton(
          onPressed: () => setState(() => data = muat()),
          child: const Text('Riwayat perubahan gagal dimuat. Coba lagi'),
        );
      }
      final row = s.data;
      if (row == null || s.connectionState != ConnectionState.done) {
        return const SizedBox.shrink();
      }
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Perubahan jadwal terakhir',
                style: Theme.of(c).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              const Text('Sebelumnya'),
              Text(jadwal(row, 'old')),
              const SizedBox(height: 8),
              const Text('Jadwal terbaru'),
              Text(
                jadwal(row, 'new'),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      );
    },
  );
}
