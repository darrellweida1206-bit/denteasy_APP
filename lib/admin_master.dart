// REFERENSI
// Praktikum Pertemuan 12, file main.dart, form tambah dan edit data lewat dialog.

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_foto.dart';
import 'denteasy_ui.dart';

// Nama jenis data dalam bahasa Indonesia untuk judul dan tombol.
String namaJenis(String jenis) => switch (jenis) {
  'doctors' => 'dokter',
  'addons' => 'add-on',
  _ => 'layanan',
};
const hariPraktik = [
  'Senin',
  'Selasa',
  'Rabu',
  'Kamis',
  'Jumat',
  'Sabtu',
  'Minggu',
];

// Form tambah dan edit data master, yaitu layanan, add-on, dan dokter. Alurnya mengikuti form tambah dan
// edit di Pertemuan 12, tetapi datanya disimpan ke Supabase.
class AdminMaster extends StatefulWidget {
  const AdminMaster({
    super.key,
    required this.db,
    required this.jenis,
    this.row,
  });
  final SupabaseClient db;
  final String jenis;
  final Map<String, dynamic>? row;
  @override
  State<AdminMaster> createState() => _AdminMasterState();
}

class _AdminMasterState extends State<AdminMaster> {
  final form = GlobalKey<FormState>();
  late final nilai = Map<String, dynamic>.from(
    widget.row ?? {'is_active': true},
  );
  bool get dokter => widget.jenis == 'doctors';
  bool get layanan => widget.jenis == 'services';
  // Kumpulan id relasi yang dicentang, yaitu layanan milik dokter atau add-on milik layanan.
  late final links = <int>{
    for (final r
        in (nilai[dokter ? 'doctor_services' : 'service_addons'] ?? []))
      r[dokter ? 'service_id' : 'addon_id'] as int,
  };
  late final jadwal = [
    for (final r in (nilai['doctor_schedules'] ?? []))
      Map<String, dynamic>.from(r),
  ];
  late final opsi = (dokter || layanan)
      ? widget.db
            .from(dokter ? 'services' : 'addons')
            .select('id,name,is_active')
            .order('name')
      : Future.value(<Map<String, dynamic>>[]);
  FotoLokal? fileFoto;
  bool sibuk = false;
  String? error;
  bool fotoBelumDipilih = false;
  // Dialog untuk menambah satu interval jam praktik dokter.
  Future<void> interval() async {
    int hari = 1;
    TimeOfDay mulai = const TimeOfDay(hour: 9, minute: 0),
        akhir = const TimeOfDay(hour: 12, minute: 0);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, ubah) => AlertDialog(
          title: const Text('Tambah interval praktik'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButton<int>(
                value: hari,
                items: [
                  for (final (i, h) in hariPraktik.indexed)
                    DropdownMenuItem(value: i + 1, child: Text(h)),
                ],
                onChanged: (v) => ubah(() => hari = v!),
              ),
              for (final awal in [true, false])
                TextButton(
                  onPressed: () async {
                    final t = await showTimePicker(
                      context: c,
                      initialTime: awal ? mulai : akhir,
                    );
                    if (t != null && c.mounted) {
                      ubah(() {
                        if (awal) {
                          mulai = t;
                        } else {
                          akhir = t;
                        }
                      });
                    }
                  },
                  child: Text(
                    '${awal ? 'Mulai' : 'Selesai'} · ${(awal ? mulai : akhir).format(c)}',
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Kembali'),
            ),
            FilledButton(
              onPressed:
                  akhir.hour * 60 + akhir.minute <=
                      mulai.hour * 60 + mulai.minute
                  ? null
                  : () => Navigator.pop(c, true),
              child: const Text('Tambahkan'),
            ),
          ],
        ),
      ),
    );
    String jam(TimeOfDay t) =>
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    if (mounted && ok == true) {
      setState(
        () => jadwal.add({
          'day_of_week': hari,
          'start_time': jam(mulai),
          'end_time': jam(akhir),
        }),
      );
    }
  }

  // Memvalidasi form, meminta konfirmasi, mengunggah foto jika ada, lalu menyimpan lewat fungsi database
  // admin_save_master.
  Future<void> simpan() async {
    if (sibuk) return;
    final formValid = form.currentState!.validate();
    final foto = nilai['image_path'] as String?;
    final perluFoto =
        layanan && fileFoto == null && (foto == null || foto.isEmpty);
    if (perluFoto) setState(() => fotoBelumDipilih = true);
    if (!formValid || perluFoto) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Simpan pengaturan?'),
        content: Text(
          nilai['is_active'] == true
              ? 'Pilihan ini berlaku untuk pemesanan berikutnya.'
              : 'Data nonaktif akan disembunyikan dari pemesanan baru.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Kembali'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (!mounted || ok != true || sibuk) return;
    setState(() {
      sibuk = true;
      error = null;
    });
    try {
      final data = {...nilai, 'links': links.toList(), 'schedules': jadwal};
      final file = fileFoto;
      if (file != null) {
        data['image_path'] = await file.unggah(widget.db);
      }
      await widget.db.rpc(
        'admin_save_master',
        params: {'p_kind': widget.jenis, 'p_data': data},
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = switch (e) {
            StorageException() => pesanUnggahFoto(e),
            PostgrestException() => e.message,
            _ => 'Gagal menyimpan. Periksa koneksi.',
          };
          sibuk = false;
        });
      }
    }
  }

  // Satu kolom isian teks atau angka dengan validasi wajib diisi.
  Widget isi(String key, String label, {bool angka = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      enabled: !sibuk,
      initialValue: nilai[key]?.toString(),
      keyboardType: angka ? TextInputType.number : TextInputType.text,
      decoration: InputDecoration(labelText: label),
      validator: (s) {
        if ((s ?? '').trim().isEmpty) return 'Wajib diisi.';
        if (angka &&
            (int.tryParse(s!) ?? -1) < (key == 'duration_minutes' ? 1 : 0)) {
          return 'Periksa angka.';
        }
        return null;
      },
      onChanged: (s) => nilai[key] = angka ? int.tryParse(s) : s.trim(),
    ),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        '${widget.row == null ? 'Tambah' : 'Edit'} ${namaJenis(widget.jenis)}',
      ),
    ),
    // Form dibuka setelah daftar pilihan relasi selesai dimuat.
    body: FutureBuilder(
      future: opsi,
      builder: (c, s) {
        if (s.hasError) {
          return const Center(
            child: Text('Pilihan gagal dimuat. Kembali dan coba lagi.'),
          );
        }
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        return Form(
          key: form,
          child: DaftarHalaman(
            children: [
              isi('name', 'Nama'),
              if (!dokter) isi('price', 'Harga (Rp)', angka: true),
              if (layanan) ...[
                isi('description', 'Deskripsi'),
                isi('duration_minutes', 'Durasi (menit)', angka: true),
                PemilihFoto(
                  judul: 'Gambar layanan',
                  foto: nilai['image_path'] as String?,
                  fotoTersimpan: widget.row?['image_path'] as String?,
                  file: fileFoto,
                  aktif: !sibuk,
                  onFile: (file) => setState(() {
                    fileFoto = file;
                    fotoBelumDipilih = false;
                  }),
                  onChanged: (foto) => setState(() {
                    fileFoto = null;
                    nilai['image_path'] = foto;
                    fotoBelumDipilih = false;
                  }),
                ),
                if (fotoBelumDipilih)
                  Text(
                    'Pilih gambar layanan sebelum menyimpan.',
                    style: TextStyle(color: Theme.of(c).colorScheme.error),
                  ),
              ],
              SwitchListTile(
                title: const Text('Aktif untuk pemesanan'),
                value: nilai['is_active'] == true,
                onChanged: (v) => setState(() => nilai['is_active'] = v),
              ),
              if (dokter || layanan) ...[
                Text(
                  dokter ? 'Layanan yang ditangani' : 'Add-on tersedia',
                  style: Theme.of(c).textTheme.titleMedium,
                ),
                for (final r in s.data!)
                  CheckboxListTile(
                    title: Text(
                      '${r['name']}${r['is_active'] ? '' : ' (nonaktif)'}',
                    ),
                    value: links.contains(r['id']),
                    onChanged: (v) => setState(() {
                      if (v == true) {
                        links.add(r['id']);
                      } else {
                        links.remove(r['id']);
                      }
                    }),
                  ),
              ],
              if (dokter) ...[
                const Divider(),
                const Text('Jam praktik mingguan (WIB)'),
                for (final j in jadwal)
                  ListTile(
                    title: Text(
                      '${hariPraktik[j['day_of_week'] - 1]} · ${j['start_time'].toString().substring(0, 5)}–${j['end_time'].toString().substring(0, 5)}',
                    ),
                    trailing: IconButton(
                      tooltip: 'Hapus interval',
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: () => setState(() => jadwal.remove(j)),
                    ),
                  ),
                OutlinedButton(
                  onPressed: interval,
                  child: const Text('Tambah interval praktik'),
                ),
              ],
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(c).colorScheme.error),
                ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: sibuk ? null : simpan,
                child: Text(sibuk ? 'Menyimpan…' : 'Simpan pengaturan'),
              ),
            ],
          ),
        );
      },
    ),
  );
}
