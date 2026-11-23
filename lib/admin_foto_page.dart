import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'denteasy_ui.dart';
import 'foto_lokal.dart';
import 'pemilih_foto.dart';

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
