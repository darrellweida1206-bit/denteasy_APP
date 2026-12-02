// REFERENSI
// Praktikum Pertemuan 12, file main.dart, alur membaca, menambah, dan mengubah data.
// UTS Moprog, file home_page.dart, menu bawah BottomNavigationBar.
// https://github.com/FerdinandJustin/UTS-Moprog
// Dokumentasi Supabase Dart, membaca data dengan select.
// https://supabase.com/docs/reference/dart/select

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_agenda.dart';
import 'notifikasi.dart';
import 'supabase_service.dart';
import 'admin_foto.dart';
import 'admin_master.dart';
import 'admin_reservasi.dart';
import 'denteasy_ui.dart';
import 'model_reservasi.dart';
import 'tutup_praktik.dart';

// Halaman utama admin dengan empat menu bawah, yaitu Jadwal, Reservasi, Katalog, dan Praktik.
class AdminPage extends StatefulWidget {
  const AdminPage({super.key, required this.db});
  final SupabaseClient db;
  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage>
    with NotifikasiJadwal<AdminPage> {
  @override
  late final kotak = KotakPasien(
    SupabaseService(widget.db, widget.db.auth.currentUser?.id ?? ''),
    (row) {
      if (!mounted) return;
      peristiwaJadwal(row);
      if (tab < 2) refresh();
    },
    (id) {
      if (mounted) bukaPushAdmin(context, kotak, id);
    },
    admin: true,
  );
  @override
  void initState() {
    super.initState();
    if (widget.db.auth.currentUser != null) kotak.mulaiPantau();
  }

  bool sedangKeluar = false;
  // Keluar dari akun admin. Token push dilepas dulu.
  Future<void> keluar() async {
    if (sedangKeluar) return;
    sedangKeluar = true;
    try {
      // Lepas token selagi sesi admin masih berlaku.
      await kotak.sebelumLogout();
      await widget.db.auth.signOut();
    } catch (_) {
      if (!mounted) return;
      unawaited(kotak.segarkanPushAdmin());
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Gagal keluar. Coba lagi.')));
    } finally {
      sedangKeluar = false;
    }
  }

  // Menu bawah yang sedang aktif.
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
  static const judul = ['Jadwal', 'Reservasi', 'Katalog', 'Praktik'];
  String get jenis => tab == 3 ? 'doctors' : katalog;
  // Memuat data sesuai menu. Akun diperiksa dulu lewat fungsi database, lalu data dibaca per 200 baris.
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

  // Berpindah antara katalog layanan dan katalog add-on.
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

  // Membuka form tambah atau edit data master.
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

  // Membuka detail reservasi.
  Future<void> detail(Map<String, dynamic> r) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AdminDetail(db: widget.db, id: r['id']),
      ),
    );
    if (mounted) refresh();
  }

  // Kartu satu reservasi untuk admin.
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
    if (tab == 0) {
      return ringkasanAgenda(
        context,
        rows,
        awalAgenda: awalAgenda,
        hariAgenda: hariAgenda,
        hanyaTinjau: hanyaTinjau,
        periodeAgenda: periodeAgenda,
        pilihHari: (hari) => setState(() {
          hariAgenda = hari;
          hanyaTinjau = false;
        }),
        pilihTinjau: (nilai) => setState(() => hanyaTinjau = nilai),
        kartu: kartu,
      );
    }
    if (tab == 1) return daftarReservasi(rows);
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

  // Daftar reservasi dengan pencarian kode atau nama, serta penyaring dokter, status, dan tanggal.
  List<Widget> daftarReservasi(List<Map<String, dynamic>> rows) {
    final now = DateTime.now();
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
    if (cariPasien) return hasilPencarianPasien(rows, mode);
    final dokterList = {
      for (final r in rows) r['doctor_id'] as int: r['doctor_name'] as String,
    };
    final kata = cari.trim().toLowerCase();
    final cocok = rows.where((baris) {
      if (dokter != null && baris['doctor_id'] != dokter) return false;
      if (status.isNotEmpty && baris['status'] != status) return false;
      final reservasi = Reservasi.fromJson(baris);
      if (tanggal != null &&
          hariKunjungan(reservasi.slot.mulai) !=
              DateTime.utc(tanggal!.year, tanggal!.month, tanggal!.day)) {
        return false;
      }
      final kodeDanNama =
          '${reservasi.kode} ${baris['profiles']?['full_name']}';
      return kodeDanNama.toLowerCase().contains(kata);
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

  // Mode cari pasien berdasarkan nama atau nomor telepon.
  List<Widget> hasilPencarianPasien(
    List<Map<String, dynamic>> rows,
    Widget mode,
  ) {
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
          (a, b) => (a['profiles']?['full_name'] ?? '').toString().compareTo(
            b['profiles']?['full_name'] ?? '',
          ),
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

  // Tombol pada menu Katalog dan Praktik, yaitu foto layar, pilihan layanan atau add-on, dan tombol
  // tambah.
  List<Widget> kontrolMaster() {
    return [
      if (tab == 2) ...[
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
        const SizedBox(height: 16),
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

  // Kerangka halaman. Bagian isi memakai FutureBuilder yang menunggu data dari Supabase.
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(tab == 0 ? 'Jadwal kunjungan' : 'Admin ${judul[tab]}'),
      actions: [
        lonceng(),
        IconButton(
          tooltip: 'Muat ulang',
          icon: const Icon(Icons.refresh),
          onPressed: refresh,
        ),
        IconButton(
          tooltip: 'Keluar',
          icon: const Icon(Icons.logout),
          onPressed: keluar,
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
              if (tab == 3 && s.hasData)
                OutlinedButton.icon(
                  onPressed: () async {
                    final ok = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            TutupPraktik(db: widget.db, dokter: s.data!),
                      ),
                    );
                    if (mounted && ok == true) refresh();
                  },
                  icon: const Icon(Icons.event_busy),
                  label: const Text('Tutup interval dokter'),
                ),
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
    // Menu bawah admin.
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
