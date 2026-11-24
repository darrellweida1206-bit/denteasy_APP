import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_master.dart';
import 'admin_foto_page.dart';
import 'checkout.dart';
import 'data.dart';
import 'denteasy_ui.dart';
import 'reservasi.dart';
import 'kalender_agenda.dart';
import 'kunjungan_admin.dart';

part 'riwayat_pasien_admin.dart';

class LencanaReservasi extends StatelessWidget {
  const LencanaReservasi(this.status, {super.key, this.jumlah});

  final String status;
  final int? jumlah;

  @override
  Widget build(BuildContext context) {
    final (latar, teks, ikon) = switch (status) {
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
              if (jumlah != null) TextSpan(text: '  $jumlah'),
            ],
          ),
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(color: teks, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

String? keteranganWaktuAdmin(Reservasi reservasi, DateTime sekarang) {
  if (reservasi.status != 'confirmed' || reservasi.mendatang(sekarang)) {
    return null;
  }
  return reservasi.slot.selesai.isAfter(sekarang)
      ? 'Jadwal sedang berlangsung'
      : 'Jadwal lewat · hasil kunjungan belum dicatat';
}

class AdminPage extends StatefulWidget {
  const AdminPage({super.key, required this.db});
  final SupabaseClient db;
  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  int tab = 0;
  String katalog = 'services', cari = '', status = '';
  int? dokter;
  DateTime? tanggal;
  DateTime awalAgenda = hariKunjungan(DateTime.now());
  DateTime? hariAgenda;
  bool hanyaTinjau = false;
  bool cariPasien = false;
  String kataPasien = '';
  final dataKatalog = <String, Future<List<Map<String, dynamic>>>>{};
  late Future<List<Map<String, dynamic>>> data = muat();
  static const judul = ['Ringkasan', 'Reservasi', 'Katalog', 'Praktik'];
  String get jenis => tab == 3 ? 'doctors' : katalog;
  Future<List<Map<String, dynamic>>> muat() async {
    final halaman = tab;
    final periode = awalAgenda;
    final tabel = jenis;
    if (await widget.db.rpc('is_clinic_admin') != true) {
      throw StateError('Akses administrator diperlukan.');
    }
    if (halaman < 2) {
      return muatKunjunganAdmin(
        widget.db,
        awalAgenda: halaman == 0 ? periode : null,
      );
    }
    final kolom = switch (tabel) {
      'services' => '*,service_addons(addon_id)',
      'doctors' => '*,doctor_services(service_id),doctor_schedules(day_of_week,start_time,end_time)',
      _ => '*',
    };
    final hasil = <Map<String, dynamic>>[];
    for (int awal = 0; ; awal += 200) {
      final query = widget.db.from(tabel).select(kolom);
      final urutan = query.order('id');
      final batch = await urutan.range(awal, awal + 199);
      hasil.addAll(batch);
      if (batch.length < 200) return hasil;
    }
  }

  void refresh() => setState(() {
    data = muat();
    if (tab == 2) dataKatalog[katalog] = data;
  });

  void pilihKatalog(String baru) {
    if (katalog == baru) return;
    setState(() {
      katalog = baru;
      data = dataKatalog.putIfAbsent(baru, muat);
    });
  }

  void periodeAgenda(DateTime awal, DateTime? hari) {
    setState(() {
      final berubah = awalAgenda != awal;
      awalAgenda = awal;
      hariAgenda = hari;
      hanyaTinjau = false;
      if (berubah) data = muat();
    });
  }

  void navigasi(int i) {
    setState(() {
      if (tab == 2) dataKatalog.clear();
      tab = i;
      data = muat();
      if (tab == 2) dataKatalog[katalog] = data;
    });
  }

  Future<void> edit([Map<String, dynamic>? row]) async {
    final berubah = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AdminMaster(db: widget.db, jenis: jenis, row: row),
      ),
    );
    if (mounted && berubah == true) {
      dataKatalog.clear();
      refresh();
    }
  }

  Future<void> detail(Map<String, dynamic> r) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AdminDetail(db: widget.db, id: r['id']),
      ),
    );
    if (mounted) refresh();
  }

  Widget kartu(Map<String, dynamic> r) {
    final a = Reservasi.fromJson(r);
    final keterangan = keteranganWaktuAdmin(a, DateTime.now());
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 10,
        ),
        title: Text(r['profiles']?['full_name'] ?? 'Pasien'),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${a.jadwal}\n${a.dokter} · ${a.kode}'),
            const SizedBox(height: 6),
            LencanaReservasi(a.status),
            if (keterangan != null) ...[
              const SizedBox(height: 4),
              Text(keterangan),
            ],
          ],
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => detail(r),
      ),
    );
  }

  List<Widget> daftar(List<Map<String, dynamic>> rows) {
    final now = DateTime.now();
    if (tab == 0) {
      final akhir = awalAgenda.add(const Duration(days: 7));
      final kelompok = kelompokKunjungan(
        rows,
        (r) => DateTime.parse(r['start_at']),
      );
      final periode = {
        for (final e in kelompok.entries)
          if (!e.key.isBefore(awalAgenda) && e.key.isBefore(akhir))
            e.key: e.value,
      };
      final tampilan = {
        for (final e in periode.entries)
          if (hariAgenda == null || hariAgenda == e.key) e.key: e.value,
      };
      final kunjungan = tampilan.values.expand((v) => v);
      bool perluTinjau(Map<String, dynamic> r) =>
          r['status'] == 'confirmed' &&
          !DateTime.parse(r['end_at']).isAfter(now);
      final untukDitinjau = kunjungan.where(perluTinjau).length;
      final tema = Theme.of(context);
      return [
        KalenderAgenda(
          awal: awalAgenda,
          pilihan: hariAgenda,
          jumlah: {for (final e in periode.entries) e.key: e.value.length},
          pindahPeriode: periodeAgenda,
          pilihHari: (hari) => setState(() {
            hariAgenda = hari;
            hanyaTinjau = false;
          }),
        ),
        const SizedBox(height: 16),
        Text(
          hariAgenda == null
              ? 'Status dalam tujuh hari'
              : MaterialLocalizations.of(context).formatFullDate(hariAgenda!),
          style: tema.textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in labelStatusReservasi.keys)
              LencanaReservasi(
                s,
                jumlah: kunjungan.where((r) => r['status'] == s).length,
              ),
          ],
        ),
        if (untukDitinjau > 0 || hanyaTinjau)
          Align(
            alignment: Alignment.centerLeft,
            child: FilterChip(
              selected: hanyaTinjau,
              label: Text('Perlu ditinjau ($untukDitinjau)'),
              onSelected: (v) => setState(() => hanyaTinjau = v),
            ),
          ),
        const SizedBox(height: 16),
        if (kunjungan.isEmpty || (hanyaTinjau && untukDitinjau == 0))
          const PesanPanel(
            'Tidak ada kunjungan untuk pilihan ini.',
            ikon: Icons.event_outlined,
          ),
        for (final hari in tampilan.entries)
          if (!hanyaTinjau || hari.value.any(perluTinjau)) ...[
            if (hariAgenda == null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  MaterialLocalizations.of(context).formatFullDate(hari.key),
                  style: tema.textTheme.titleMedium,
                ),
              ),
            for (final r in hari.value)
              if (!hanyaTinjau || perluTinjau(r)) kartu(r),
          ],
      ];
    }
    if (tab == 1) {
      final mode = Wrap(
        spacing: 8,
        children: [
          ChoiceChip(
            label: const Text('Daftar reservasi'),
            selected: !cariPasien,
            onSelected: (_) => setState(() => cariPasien = false),
          ),
          ChoiceChip(
            label: const Text('Cari pasien'),
            selected: cariPasien,
            onSelected: (_) => setState(() => cariPasien = true),
          ),
        ],
      );
      if (cariPasien) {
        final pasien = <String, Map<String, dynamic>>{};
        for (final r in rows) {
          pasien[r['user_id'] as String] = r;
        }
        final kata = kataPasien.trim().toLowerCase();
        final cocok =
            pasien.values.where((r) {
              final profil = r['profiles'];
              return '${profil?['full_name'] ?? ''} ${profil?['phone'] ?? ''}'
                  .toLowerCase()
                  .contains(kata);
            }).toList()..sort(
              (a, b) => (a['profiles']?['full_name'] ?? '')
                  .toString()
                  .compareTo(b['profiles']?['full_name'] ?? ''),
            );
        return [
          mode,
          const SizedBox(height: 12),
          TextFormField(
            key: const ValueKey('cari-pasien'),
            initialValue: kataPasien,
            decoration: const InputDecoration(
              labelText: 'Nama atau nomor telepon pasien',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (v) => setState(() => kataPasien = v),
          ),
          const SizedBox(height: 12),
          if (cocok.isEmpty) const Text('Tidak ada pasien yang cocok.'),
          for (final r in cocok)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(r['profiles']?['full_name'] ?? 'Pasien'),
                subtitle: Text(r['profiles']?['phone'] ?? ''),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  await bukaRiwayatPasien(context, widget.db, r);
                  if (mounted) refresh();
                },
              ),
            ),
        ];
      }
      final dokterList = {
        for (final r in rows) r['doctor_id'] as int: r['doctor_name'] as String,
      };
      final cocok = rows.where((r) {
        final a = Reservasi.fromJson(r);
        return (dokter == null || dokter == r['doctor_id']) &&
            (status.isEmpty || a.status == status) &&
            (tanggal == null ||
                tanggalApi(tanggal!) == tanggalApi(waktuWib(a.slot.mulai))) &&
            ('${a.kode} ${r['profiles']?['full_name']}'.toLowerCase().contains(
              cari.toLowerCase().trim(),
            ));
      });
      return [
        mode,
        const SizedBox(height: 12),
        TextFormField(
          key: const ValueKey('cari-reservasi'),
          initialValue: cari,
          decoration: const InputDecoration(
            labelText: 'Cari kode booking atau nama pasien',
          ),
          onChanged: (v) => setState(() => cari = v),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          initialValue: dokterList.containsKey(dokter) ? dokter : null,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Dokter'),
          items: [
            const DropdownMenuItem(value: null, child: Text('Semua dokter')),
            for (final e in dokterList.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: (v) => setState(() => dokter = v),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: status,
          decoration: const InputDecoration(labelText: 'Status'),
          items: [
            const DropdownMenuItem(value: '', child: Text('Semua status')),
            for (final item in labelStatusReservasi.entries)
              DropdownMenuItem(value: item.key, child: Text(item.value)),
          ],
          onChanged: (v) => setState(() => status = v ?? ''),
        ),
        Wrap(
          children: [
            TextButton(
              onPressed: () async {
                final v = await showDatePicker(
                  context: context,
                  initialDate: tanggal ?? now,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                );
                if (mounted && v != null) setState(() => tanggal = v);
              },
              child: Text(
                tanggal == null ? 'Filter tanggal' : tanggalKlinik(tanggal!),
              ),
            ),
            if (tanggal != null)
              TextButton(
                onPressed: () => setState(() => tanggal = null),
                child: const Text('Semua tanggal'),
              ),
          ],
        ),
        if (cocok.isEmpty) const Text('Tidak ada reservasi yang cocok.'),
        ...cocok.map(kartu),
      ];
    }
    return [
      if (rows.isEmpty) const Text('Belum ada data.'),
      for (final r in rows)
        Card(
          child: ListTile(
            title: Text(r['name']),
            subtitle: Text(r['is_active'] ? 'Aktif' : 'Nonaktif'),
            trailing: const Icon(Icons.edit_outlined),
            onTap: () => edit(r),
          ),
        ),
    ];
  }

  List<Widget> kontrolMaster() {
    return [
      if (tab == 2)
        Wrap(
          spacing: 8,
          children: [
            for (final k in ['services', 'addons'])
              ChoiceChip(
                label: Text(k == 'services' ? 'Layanan' : 'Add-on'),
                selected: katalog == k,
                onSelected: (_) => pilihKatalog(k),
              ),
          ],
        ),
      if (tab == 2) ...[
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () async {
            final berhasil = await Navigator.push<bool>(
              context,
              MaterialPageRoute(builder: (_) => AdminFotoPage(db: widget.db)),
            );
            if (mounted && berhasil == true) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Foto berhasil disimpan.')),
              );
            }
          },
          icon: const Icon(Icons.image_outlined),
          label: const Text('Foto layar awal dan login'),
        ),
      ],
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: () => edit(),
        icon: const Icon(Icons.add),
        label: Text('Tambah ${namaJenis(jenis)}'),
      ),
      const SizedBox(height: 12),
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('Admin ${judul[tab]}'),
      actions: [
        IconButton(
          tooltip: 'Muat ulang',
          icon: const Icon(Icons.refresh),
          onPressed: refresh,
        ),
        IconButton(
          tooltip: 'Keluar',
          icon: const Icon(Icons.logout),
          onPressed: () async {
            try {
              await widget.db.auth.signOut();
            } catch (_) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Gagal keluar. Coba lagi.')),
                );
              }
            }
          },
        ),
      ],
    ),
    body: SafeArea(
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: data,
        builder: (c, s) {
          return DaftarHalaman(
            key: ValueKey(tab),
            children: [
              if (tab >= 2) ...kontrolMaster(),
              if (s.connectionState != ConnectionState.done)
                const LinearProgressIndicator()
              else if (s.hasError)
                TextButton(
                  onPressed: refresh,
                  child: const Text('Data admin gagal dimuat. Coba lagi'),
                )
              else
                ...daftar(s.data!),
            ],
          );
        },
      ),
    ),
    bottomNavigationBar: BottomNavigationBar(
      type: BottomNavigationBarType.fixed,
      currentIndex: tab,
      onTap: navigasi,
      items: [
        for (final (i, label) in judul.indexed)
          BottomNavigationBarItem(
            icon: Icon(
              [
                Icons.dashboard,
                Icons.calendar_month,
                Icons.list_alt,
                Icons.medical_services,
              ][i],
            ),
            label: label,
          ),
      ],
    ),
  );
}

enum _TindakanReservasi {
  batalkan('cancel', 'Batalkan kunjungan?'),
  selesai('complete', 'Tandai kunjungan selesai?'),
  tidakHadir('no_show', 'Tandai pasien tidak hadir?');

  const _TindakanReservasi(this.kode, this.judul);

  final String kode;
  final String judul;
}

class AdminDetail extends StatefulWidget {
  const AdminDetail({
    super.key,
    required this.db,
    required this.id,
    this.tampilkanRiwayat = true,
  });
  final SupabaseClient db;
  final String id;
  final bool tampilkanRiwayat;
  @override
  State<AdminDetail> createState() => _AdminDetailState();
}

class _AdminDetailState extends State<AdminDetail> {
  late Future<Map<String, dynamic>> data = muatDetail();
  Future<Map<String, dynamic>> muatDetail() async => await widget.db
      .from('reservations')
      .select(
        '*,profiles(full_name,phone),reservation_items(*,reservation_item_addons(*)),payments(method)',
      )
      .eq('id', widget.id)
      .single();
  bool sibuk = false;
  String? error;
  Future<void> tindakan(_TindakanReservasi pilihan) async {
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
              child: const Text('Konfirmasi'),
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
        'admin_reservation',
        params: {
          'p_id': widget.id,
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
            for (final i in r['reservation_items'])
              ListTile(
                title: Text(i['service_name']),
                subtitle: Text(
                  [
                    for (final x in i['reservation_item_addons'])
                      '${x['addon_name']} · ${formattingHarga(x['price'])}',
                  ].join('\n'),
                ),
                trailing: Text(formattingHarga(i['line_total'])),
              ),
            Text('Total ${formattingHarga(a.total)}'),
            Text(
              'Deposit simulasi (${r['payments']?['method'] ?? '—'}) · ${formattingHarga(a.deposit)}',
            ),
            Text('Estimasi sisa · ${formattingHarga(a.sisaBayar)}'),
            if (a.alasan != null) Text('Alasan pembatalan · ${a.alasan}'),
            const SizedBox(height: 16),
            if (error != null) Text(error!),
            if (a.mendatang(now))
              OutlinedButton(
                onPressed: sibuk
                    ? null
                    : () => tindakan(_TindakanReservasi.batalkan),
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
