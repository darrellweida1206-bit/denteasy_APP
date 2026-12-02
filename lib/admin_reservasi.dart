// REFERENSI
// UTS Moprog, file ringkasan_page.dart, rincian layanan, add-on, dan total.
// https://github.com/FerdinandJustin/UTS-Moprog
// Dokumentasi Supabase Dart, memanggil fungsi database dengan rpc.
// https://supabase.com/docs/reference/dart/rpc

import 'package:flutter/material.dart';

import 'perubahan_jadwal.dart';
import 'usulan_jadwal.dart';
import 'notifikasi.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'denteasy_ui.dart';
import 'model_reservasi.dart';

// Mengambil reservasi untuk admin, bisa dibatasi pada satu minggu agenda atau satu pasien. Dibaca per 200 baris.
Future<List<Map<String, dynamic>>> muatKunjunganAdmin(
  SupabaseClient db, {
  DateTime? awalAgenda,
  String? pasienId,
}) async {
  final kolom = [
    '*',
    'profiles(full_name,phone)',
    if (pasienId != null) 'reservation_items(service_name)',
  ].join(',');
  var query = db.from('reservations').select(kolom);
  if (pasienId != null) query = query.eq('user_id', pasienId);
  if (awalAgenda != null) {
    // awalAgenda menyimpan tanggal kalender WIB. Konversi tengah malam ke UTC.
    final awal = DateTime.utc(
      awalAgenda.year,
      awalAgenda.month,
      awalAgenda.day,
    ).subtract(const Duration(hours: 7));
    query = query
        .gte('start_at', awal.toIso8601String())
        .lt('start_at', awal.add(const Duration(days: 7)).toIso8601String());
  }
  final hasil = <Map<String, dynamic>>[];
  for (int offset = 0; ; offset += 200) {
    final batch = await query
        .order('start_at', ascending: true)
        .order('id', ascending: true)
        .range(offset, offset + 199);
    hasil.addAll(batch);
    if (batch.length < 200) return hasil;
  }
}

// Warna dan ikon untuk setiap status reservasi.
(Color, Color, IconData) tampilanStatusReservasi(String status) =>
    switch (status) {
      'completed' => (
        const Color(0xFFE9F5EE),
        const Color(0xFF245A3E),
        Icons.task_alt,
      ),
      'cancelled' => (
        const Color(0xFFFBEDEE),
        const Color(0xFF8C303A),
        Icons.event_busy_outlined,
      ),
      'no_show' => (
        latarTidakHadir,
        warnaTidakHadir,
        Icons.person_off_outlined,
      ),
      _ => (
        const Color(0xFFEAF2FD),
        const Color(0xFF24558B),
        Icons.event_available_outlined,
      ),
    };

// Lencana kecil berisi status reservasi.
class LencanaReservasi extends StatelessWidget {
  const LencanaReservasi(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (latar, teks, ikon) = tampilanStatusReservasi(status);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: latar,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text.rich(
          TextSpan(
            children: [
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Icon(ikon, size: 16, color: teks),
              ),
              TextSpan(text: '  ${labelStatusReservasi[status] ?? status}'),
            ],
          ),
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(color: teks, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

// Keterangan tambahan untuk kunjungan yang sedang berlangsung atau sudah lewat.
String? keteranganWaktuAdmin(Reservasi reservasi, DateTime sekarang) {
  if (reservasi.status != 'confirmed' || reservasi.mendatang(sekarang)) {
    return null;
  }
  return reservasi.slot.selesai.isAfter(sekarang)
      ? 'Jadwal sedang berlangsung'
      : 'Jadwal lewat · hasil kunjungan belum dicatat';
}

// Tindakan admin pada reservasi, yaitu batalkan, tandai selesai, atau tandai tidak hadir.
enum _TindakanReservasi {
  batalkan('cancel', 'Batalkan kunjungan?'),
  selesai('complete', 'Tandai kunjungan selesai?'),
  tidakHadir('no_show', 'Tandai pasien tidak hadir?');

  const _TindakanReservasi(this.kode, this.judul);

  final String kode;
  final String judul;
}

// Halaman detail reservasi untuk admin, berisi data pasien, rincian biaya, dan tombol tindakan.
class AdminDetail extends StatefulWidget {
  const AdminDetail({
    super.key,
    required this.db,
    required this.id,
    this.asalUsulan,
    this.tampilkanRiwayat = true,
  });
  final SupabaseClient db;
  final String id;
  final bool tampilkanRiwayat;
  final String? asalUsulan;
  @override
  State<AdminDetail> createState() => _AdminDetailState();
}

class _AdminDetailState extends State<AdminDetail>
    with DetailJadwalAktif<AdminDetail> {
  @override
  String get idKunjungan => widget.id;
  int revisi = 0;
  @override
  void perbaruiKunjungan() => setState(() {
    data = muatDetail();
    revisi++;
  });
  late Future<Map<String, dynamic>> data = muatDetail();
  // Mengambil satu reservasi lengkap dengan profil pasien, layanan, add-on, dan pembayaran.
  Future<Map<String, dynamic>> muatDetail() async => await widget.db
      .from('reservations')
      .select(
        '*,profiles(full_name,phone),reservation_items(*,reservation_item_addons(*)),payments(method)',
      )
      .eq('id', widget.id)
      .single();
  bool sibuk = false;
  String? error;
  // Menampilkan dialog konfirmasi lalu menjalankan tindakan admin lewat fungsi database. Pembatalan
  // wajib disertai alasan.
  Future<void> tindakan(_TindakanReservasi pilihan, [int? versi]) async {
    final batal = pilihan == _TindakanReservasi.batalkan;
    String alasan = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, ubah) => AlertDialog(
          title: Text(pilihan.judul),
          content: batal
              ? TextField(
                  decoration: const InputDecoration(
                    labelText: 'Alasan untuk pasien',
                  ),
                  onChanged: (v) => ubah(() => alasan = v.trim()),
                )
              : null,
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Kembali'),
            ),
            FilledButton(
              onPressed: batal && alasan.isEmpty
                  ? null
                  : () => Navigator.pop(c, true),
              style: batal
                  ? FilledButton.styleFrom(
                      backgroundColor: Theme.of(c).colorScheme.error,
                      foregroundColor: Theme.of(c).colorScheme.onError,
                    )
                  : null,
              child: Text(batal ? 'Ya, batalkan' : 'Konfirmasi'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      sibuk = true;
      error = null;
    });
    try {
      await widget.db.rpc(
        batal && versi != null ? 'cancel_visit_version' : 'admin_reservation',
        params: {
          'p_id': widget.id,
          if (batal && versi != null)
            'p_version': versi
          else
            'p_action': pilihan.kode,
          'p_reason': alasan,
        },
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          sibuk = false;
          error = e is PostgrestException
              ? e.message
              : 'Perubahan gagal. Periksa koneksi.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Detail kunjungan')),
    body: FutureBuilder(
      future: data,
      builder: (c, s) {
        if (s.hasError) {
          return const Center(
            child: Text('Detail gagal dimuat. Kembali dan coba lagi.'),
          );
        }
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final r = s.data!;
        final a = Reservasi.fromJson(r);
        final now = DateTime.now();
        final keterangan = keteranganWaktuAdmin(a, now);
        final tema = Theme.of(c);
        final profil = r['profiles'];
        final telepon = profil?['phone'] as String? ?? '';
        Widget barisBiaya(String label, String nominal, TextStyle? gaya) => Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(flex: 3, child: Text(label, style: gaya)),
            const SizedBox(width: 16),
            Expanded(
              flex: 2,
              child: Text(nominal, style: gaya, textAlign: TextAlign.right),
            ),
          ],
        );

        final layanan = List<Map<String, dynamic>>.from(r['reservation_items']);
        final gayaRincian = tema.textTheme.bodyMedium?.copyWith(
          color: tema.colorScheme.onSurfaceVariant,
        );
        return DaftarHalaman(
          children: [
            Text(a.kode, style: tema.textTheme.titleLarge),
            Align(
              alignment: Alignment.centerLeft,
              child: LencanaReservasi(a.status),
            ),
            if (keterangan != null) Text(keterangan),
            const Divider(),
            LayoutBuilder(
              builder: (context, batas) => Row(
                children: [
                  Expanded(
                    child: Text(
                      profil?['full_name'] ?? 'Pasien',
                      style: tema.textTheme.titleMedium,
                    ),
                  ),
                  if (widget.tampilkanRiwayat) ...[
                    const SizedBox(width: 12),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: batas.maxWidth / 2),
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
                          ),
                        ),
                        icon: const Icon(Icons.history, size: 18),
                        label: const Text('Lihat riwayat pasien'),
                        onPressed: sibuk
                            ? null
                            : () async {
                                await bukaRiwayatPasien(context, widget.db, r);
                                if (mounted) {
                                  setState(() {
                                    data = muatDetail();
                                  });
                                }
                              },
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (telepon.isNotEmpty)
              Text(
                telepon,
                style: tema.textTheme.bodyMedium?.copyWith(
                  color: tema.colorScheme.onSurfaceVariant,
                ),
              ),
            const SizedBox(height: 12),
            Text(a.dokter),
            Text(a.jadwal),
            const Divider(),
            if (layanan.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Layanan', style: tema.textTheme.titleSmall),
              for (final item in layanan) ...[
                const SizedBox(height: 12),
                barisBiaya(
                  item['service_name'],
                  formattingHarga(item['line_total']),
                  tema.textTheme.titleMedium,
                ),
                for (final addon in item['reservation_item_addons']) ...[
                  const SizedBox(height: 4),
                  barisBiaya(
                    addon['addon_name'],
                    formattingHarga(addon['price']),
                    gayaRincian,
                  ),
                ],
              ],
              const SizedBox(height: 12),
              const Divider(),
            ],
            const SizedBox(height: 8),
            barisBiaya(
              'Total',
              formattingHarga(a.total),
              tema.textTheme.titleSmall,
            ),
            const SizedBox(height: 6),
            barisBiaya(
              'Deposit simulasi (${r['payments']?['method'] ?? '—'})',
              formattingHarga(a.deposit),
              gayaRincian,
            ),
            const SizedBox(height: 4),
            barisBiaya(
              'Estimasi sisa',
              formattingHarga(a.sisaBayar),
              gayaRincian,
            ),
            if (a.alasan != null) Text('Alasan pembatalan · ${a.alasan}'),
            const SizedBox(height: 16),
            if (error != null) Text(error!),
            if (a.versi != null) ...[
              PanelRiwayatPindah(db: widget.db, reservasi: a),
              PanelUsulanJadwal(
                key: ValueKey((a.versi, revisi)),
                db: widget.db,
                reservasi: a,
                admin: true,
                asalUsulan: widget.asalUsulan,
              ),
            ],
            if (a.mendatang(now) && a.versi != null)
              OutlinedButton.icon(
                onPressed: sibuk
                    ? null
                    : () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PilihPengganti(
                              db: widget.db,
                              kunjungan: a,
                              items: List<Map<String, dynamic>>.from(
                                r['reservation_items'],
                              ),
                              admin: true,
                            ),
                          ),
                        );
                        if (mounted) {
                          setState(() {
                            data = muatDetail();
                            revisi++;
                          });
                        }
                      },
                icon: const Icon(Icons.edit_calendar),
                label: const Text('Ajukan perubahan jadwal'),
              ),
            if (a.mendatang(now) && a.versi != null) const SizedBox(height: 12),
            if (a.mendatang(now))
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: tema.colorScheme.error,
                ),
                onPressed: sibuk
                    ? null
                    : () => tindakan(_TindakanReservasi.batalkan, a.versi),
                child: const Text('Batalkan reservasi'),
              ),
            if (a.status == 'confirmed' && !a.slot.selesai.isAfter(now)) ...[
              FilledButton(
                onPressed: sibuk
                    ? null
                    : () => tindakan(_TindakanReservasi.selesai),
                child: const Text('Tandai selesai'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: sibuk
                    ? null
                    : () => tindakan(_TindakanReservasi.tidakHadir),
                style: OutlinedButton.styleFrom(
                  foregroundColor: warnaTidakHadir,
                ),
                icon: const Icon(Icons.person_off_outlined),
                label: const Text('Tandai tidak hadir'),
              ),
            ],
          ],
        );
      },
    ),
  );
}

// Membuka riwayat seluruh reservasi seorang pasien.
Future<void> bukaRiwayatPasien(
  BuildContext context,
  SupabaseClient db,
  Map<String, dynamic> reservasi,
) => Navigator.push<void>(
  context,
  MaterialPageRoute(
    builder: (_) => _RiwayatPasienAdmin(
      db: db,
      pasienId: reservasi['user_id'] as String,
      nama: reservasi['profiles']?['full_name'] ?? 'Pasien',
      telepon: reservasi['profiles']?['phone'] ?? '',
    ),
  ),
);

// Halaman riwayat pasien untuk admin, dikelompokkan per hari.
class _RiwayatPasienAdmin extends StatefulWidget {
  const _RiwayatPasienAdmin({
    required this.db,
    required this.pasienId,
    required this.nama,
    required this.telepon,
  });
  final SupabaseClient db;
  final String pasienId;
  final String nama;
  final String telepon;
  @override
  State<_RiwayatPasienAdmin> createState() => _RiwayatPasienAdminState();
}

class _RiwayatPasienAdminState extends State<_RiwayatPasienAdmin> {
  late Future<List<Map<String, dynamic>>> data = muat();
  Future<List<Map<String, dynamic>>> muat() =>
      muatKunjunganAdmin(widget.db, pasienId: widget.pasienId);
  void refresh() => setState(() {
    data = muat();
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Riwayat pasien'),
      actions: [
        IconButton(
          onPressed: refresh,
          tooltip: 'Muat ulang',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: FutureBuilder(
        future: data,
        builder: (context, s) {
          if (s.hasError) {
            return Center(
              child: TextButton(
                onPressed: refresh,
                child: const Text('Riwayat gagal dimuat. Coba lagi'),
              ),
            );
          }
          if (s.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final kelompok = kelompokKunjungan(
            s.data!,
            (r) => DateTime.parse(r['start_at']),
            hariTerbaruDulu: true,
          );
          return DaftarHalaman(
            children: [
              Text(widget.nama, style: Theme.of(context).textTheme.titleLarge),
              if (widget.telepon.isNotEmpty) Text(widget.telepon),
              if (kelompok.isEmpty)
                const PesanPanel('Belum ada reservasi.', ikon: Icons.history),
              for (final hari in kelompok.entries) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
                  child: Text(
                    MaterialLocalizations.of(context).formatFullDate(hari.key),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                for (final r in hari.value)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      title: Text(
                        (r['reservation_items'] as List)
                            .map((i) => i['service_name'])
                            .join(', '),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${Slot.fromJson(r).rentang}\n${r['doctor_name']} · ${r['booking_code']}',
                          ),
                          LencanaReservasi(r['status']),
                        ],
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => AdminDetail(
                              db: widget.db,
                              id: r['id'],
                              tampilkanRiwayat: false,
                            ),
                          ),
                        );
                        if (mounted) refresh();
                      },
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    ),
  );
}
