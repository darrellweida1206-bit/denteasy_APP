// REFERENSI
// Paket file_selector, memilih file dari perangkat.
// https://pub.dev/packages/file_selector
// Dokumentasi Supabase Dart, mengunggah file ke Storage.
// https://supabase.com/docs/reference/dart/storage-from-upload

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'denteasy_ui.dart';
import 'model_reservasi.dart';

// Jenis file gambar yang boleh dipilih lewat file_selector.
const tipeFotoLokal = XTypeGroup(
  label: 'Gambar JPG, PNG, atau WebP',
  extensions: ['jpg', 'jpeg', 'png', 'webp'],
  mimeTypes: ['image/jpeg', 'image/png', 'image/webp'],
  uniformTypeIdentifiers: ['public.jpeg', 'public.png', 'org.webmproject.webp'],
);

// Foto dari perangkat yang sudah diperiksa dan siap diunggah ke Supabase Storage.
class FotoLokal {
  FotoLokal._(this.nama, this.bytes, this.tipe, String ekstensi)
    : _path = '${requestIdBaru()}/${_namaAman(nama, ekstensi)}';

  final String nama;
  final Uint8List bytes;
  final String tipe;
  final String _path;
  String? _url;

  static String _namaAman(String nama, String ekstensi) {
    final dasar = nama
        .replaceFirst(RegExp(r'\.[^.]*$'), '')
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_');
    final singkat = dasar.length > 90 ? dasar.substring(0, 90) : dasar;
    return '${singkat.isEmpty ? 'foto' : singkat}.$ekstensi';
  }

  // Memeriksa foto. Ukuran maksimal 5 MB, jenis dibaca dari isi file, dan dimensi maksimal 6000 piksel.
  static Future<FotoLokal> buka(XFile file) async {
    const batas = 5 * 1024 * 1024;
    if (await file.length() > batas) {
      throw const FormatException('Ukuran foto maksimal 5 MB.');
    }
    final bytes = await file.readAsBytes();
    if (bytes.length > batas) {
      throw const FormatException('Ukuran foto maksimal 5 MB.');
    }
    final (tipe, ekstensi) = switch (bytes) {
      [255, 216, 255, ...] => ('image/jpeg', 'jpg'),
      [137, 80, 78, 71, 13, 10, 26, 10, ...] => ('image/png', 'png'),
      [82, 73, 70, 70, _, _, _, _, 87, 69, 66, 80, ...] => (
        'image/webp',
        'webp',
      ),
      _ => throw const FormatException('Pilih foto JPG, PNG, atau WebP.'),
    };
    final codec = await ui.instantiateImageCodecWithSize(
      await ui.ImmutableBuffer.fromUint8List(bytes),
      getTargetSize: (lebar, tinggi) {
        if (lebar > 6000 || tinggi > 6000) {
          throw const FormatException(
            'Dimensi foto maksimal 6000 × 6000 piksel.',
          );
        }
        return const ui.TargetImageSize(width: 120);
      },
    );
    try {
      final frame = await codec.getNextFrame();
      frame.image.dispose();
    } finally {
      codec.dispose();
    }
    return FotoLokal._(file.name, bytes, tipe, ekstensi);
  }

  // Mengunggah foto ke bucket Supabase Storage lalu mengembalikan alamat publiknya.
  Future<String> unggah(SupabaseClient db) async {
    if (_url case final url?) return url;
    final bucket = db.storage.from('customer-photos');
    try {
      await bucket.uploadBinary(
        _path,
        bytes,
        fileOptions: FileOptions(contentType: tipe, cacheControl: '3600'),
      );
    } on StorageException catch (error) {
      // Path unik per pilihan. Respons duplikat dapat muncul setelah retry.
      if (error.statusCode != '409') rethrow;
    }
    return _url = bucket.getPublicUrl(_path);
  }
}

// Pesan error yang mudah dipahami saat unggah foto gagal.
String pesanUnggahFoto(StorageException error) {
  final pesan = error.message.toLowerCase();
  if (pesan.contains('bucket not found')) {
    return 'Aktifkan penyimpanan foto dengan menjalankan upgrade_customer_photo_upload.sql.';
  }
  return 'Foto gagal diunggah. Periksa koneksi dan akses admin, lalu coba lagi.';
}

// Komponen pemilih foto, dipakai di form layanan dan halaman foto layar.
class PemilihFoto extends StatefulWidget {
  const PemilihFoto({
    super.key,
    required this.judul,
    required this.foto,
    required this.fotoTersimpan,
    required this.file,
    required this.onChanged,
    required this.onFile,
    required this.aktif,
  });

  final String judul;
  final String? foto;
  final String? fotoTersimpan;
  final FotoLokal? file;
  final ValueChanged<String> onChanged;
  final ValueChanged<FotoLokal?> onFile;
  final bool aktif;

  @override
  State<PemilihFoto> createState() => _PemilihFotoState();
}

class _PemilihFotoState extends State<PemilihFoto> {
  bool memilih = false;
  String? pesan;

  // Membuka dialog pilih file lalu memeriksa fotonya.
  Future<void> pilihFile() async {
    setState(() {
      memilih = true;
      pesan = null;
    });
    try {
      final file = await openFile(acceptedTypeGroups: [tipeFotoLokal]);
      if (file == null || !mounted) return;
      final foto = await FotoLokal.buka(file);
      if (mounted && widget.aktif) widget.onFile(foto);
    } catch (error) {
      if (mounted) {
        setState(
          () => pesan = error is FormatException
              ? error.message
              : 'File foto tidak bisa dibuka. Coba pilih gambar lain.',
        );
      }
    } finally {
      if (mounted) setState(() => memilih = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final foto = widget.foto;
    final file = widget.file;
    final dariAset = fotoBawaan.containsKey(foto);
    final pratinjau = dariAset ? foto : widget.fotoTersimpan;
    final uriPratinjau = pratinjau == null ? null : Uri.tryParse(pratinjau);
    final nama =
        file?.nama ??
        (uriPratinjau != null &&
                uriPratinjau.pathSegments.isNotEmpty &&
                uriPratinjau.pathSegments.last.isNotEmpty
            ? uriPratinjau.pathSegments.last
            : 'Foto belum dipilih');
    const ikon = Center(child: Icon(Icons.image_outlined));
    Widget gambar = ikon;
    if (file != null) {
      gambar = Image.memory(
        file.bytes,
        fit: BoxFit.cover,
        cacheWidth: 180,
        errorBuilder: (_, _, _) => ikon,
      );
    } else if (pratinjau != null && pratinjau.isNotEmpty) {
      gambar = FotoDentEasy(pratinjau, errorBuilder: (_, _, _) => ikon);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.judul, style: tema.textTheme.titleMedium),
        const SizedBox(height: 8),
        Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 72,
                height: 56,
                child: ColoredBox(
                  color: tema.colorScheme.surfaceContainerHighest,
                  child: gambar,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Tooltip(
                message: nama,
                child: Text(nama, maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
            ),
            if (file != null)
              IconButton(
                tooltip: 'Batalkan pilihan file',
                onPressed: widget.aktif ? () => widget.onFile(null) : null,
                icon: const Icon(Icons.close),
              ),
          ],
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: widget.aktif && !memilih ? pilihFile : null,
          icon: const Icon(Icons.upload_file_outlined),
          label: Text(memilih ? 'Membuka file…' : 'Pilih file foto'),
        ),
        if (pesan != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              pesan!,
              style: TextStyle(color: tema.colorScheme.error),
            ),
          ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          maintainState: true,
          title: const Text('Pilihan gambar lain'),
          children: [
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: dariAset || foto == null ? foto : '',
              decoration: const InputDecoration(
                labelText: 'Foto bawaan atau tautan',
              ),
              items: [
                for (final pilihan in fotoBawaan.entries)
                  DropdownMenuItem(
                    value: pilihan.key,
                    child: Text(pilihan.value),
                  ),
                const DropdownMenuItem(
                  value: '',
                  child: Text('Tautan gambar HTTPS'),
                ),
              ],
              onChanged: widget.aktif
                  ? (nilai) => widget.onChanged(nilai!)
                  : null,
            ),
            if (foto != null && !dariAset) ...[
              const SizedBox(height: 12),
              TextFormField(
                enabled: widget.aktif,
                initialValue: foto,
                decoration: const InputDecoration(
                  labelText: 'URL gambar publik',
                ),
                keyboardType: TextInputType.url,
                validator: (nilai) =>
                    file != null || tautanFotoValid(nilai?.trim() ?? '')
                    ? null
                    : 'Masukkan tautan gambar HTTPS yang valid.',
                onChanged: (nilai) => widget.onChanged(nilai.trim()),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

// Halaman admin untuk mengganti foto layar awal dan layar masuk.
class AdminFotoPage extends StatefulWidget {
  const AdminFotoPage({super.key, required this.db});

  final SupabaseClient db;

  @override
  State<AdminFotoPage> createState() => _AdminFotoPageState();
}

class _AdminFotoPageState extends State<AdminFotoPage> {
  final form = GlobalKey<FormState>();
  late Future<Map<String, dynamic>> foto = muatFoto();
  final perubahan = <String, String>{};
  final fileFoto = <String, FotoLokal>{};
  bool get adaPerubahan => perubahan.isNotEmpty || fileFoto.isNotEmpty;
  bool sibuk = false;
  String? pesanError;

  Future<Map<String, dynamic>> muatFoto() => widget.db
      .from('customer_images')
      .select('welcome_image,login_image')
      .single();

  // Mengunggah foto yang dipilih lalu memperbarui tabel customer_images.
  Future<void> simpan() async {
    if (sibuk || !adaPerubahan || !form.currentState!.validate()) return;
    setState(() {
      sibuk = true;
      pesanError = null;
    });
    try {
      final data = {...perubahan};
      for (final pilihan in fileFoto.entries) {
        data[pilihan.key] = await pilihan.value.unggah(widget.db);
      }
      await widget.db
          .from('customer_images')
          .update(data)
          .eq('id', true)
          .select('id')
          .single();
      if (mounted) Navigator.pop(context, true);
    } on StorageException catch (error) {
      if (mounted) {
        setState(() {
          pesanError = pesanUnggahFoto(error);
          sibuk = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          pesanError = 'Foto gagal disimpan. Periksa koneksi dan akses admin.';
          sibuk = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Foto layar awal dan login')),
    body: SafeArea(
      child: FutureBuilder<Map<String, dynamic>>(
        future: foto,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            final error = snapshot.error;
            final belumAktif =
                error is PostgrestException &&
                (error.code == 'PGRST205' || error.code == '42P01');
            return DaftarHalaman(
              children: [
                PesanPanel(
                  belumAktif
                      ? 'Jalankan upgrade_customer_images.sql di Supabase untuk mengatur foto.'
                      : 'Pengaturan foto gagal dimuat. Periksa koneksi lalu coba lagi.',
                  ikon: Icons.image_not_supported_outlined,
                  aksi: TextButton(
                    onPressed: () => setState(() => foto = muatFoto()),
                    child: const Text('Muat ulang'),
                  ),
                ),
              ],
            );
          }
          final tersimpan = snapshot.data!;
          return Form(
            key: form,
            child: DaftarHalaman(
              children: [
                for (final (kolom, judul) in [
                  ('welcome_image', 'Foto layar awal'),
                  ('login_image', 'Foto layar masuk'),
                ]) ...[
                  PemilihFoto(
                    judul: judul,
                    foto: perubahan[kolom] ?? tersimpan[kolom] as String,
                    fotoTersimpan: tersimpan[kolom] as String,
                    file: fileFoto[kolom],
                    aktif: !sibuk,
                    onFile: (file) => setState(() {
                      if (file == null) {
                        fileFoto.remove(kolom);
                      } else {
                        fileFoto[kolom] = file;
                      }
                    }),
                    onChanged: (nilai) => setState(() {
                      fileFoto.remove(kolom);
                      if (nilai == tersimpan[kolom]) {
                        perubahan.remove(kolom);
                      } else {
                        perubahan[kolom] = nilai;
                      }
                    }),
                  ),
                  const SizedBox(height: 16),
                ],
                if (pesanError != null) ...[
                  PesanPanel(pesanError!, ikon: Icons.error_outline),
                  const SizedBox(height: 12),
                ],
                FilledButton(
                  onPressed: sibuk || !adaPerubahan ? null : simpan,
                  child: Text(sibuk ? 'Menyimpan…' : 'Simpan foto'),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}
