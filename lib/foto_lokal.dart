import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'checkout.dart';

const tipeFotoLokal = XTypeGroup(
  label: 'Gambar JPG, PNG, atau WebP',
  extensions: ['jpg', 'jpeg', 'png', 'webp'],
  mimeTypes: ['image/jpeg', 'image/png', 'image/webp'],
  uniformTypeIdentifiers: ['public.jpeg', 'public.png', 'org.webmproject.webp'],
);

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

String pesanUnggahFoto(StorageException error) {
  final pesan = error.message.toLowerCase();
  if (pesan.contains('bucket not found')) {
    return 'Aktifkan penyimpanan foto dengan menjalankan upgrade_customer_photo_upload.sql.';
  }
  return 'Foto gagal diunggah. Periksa koneksi dan akses admin, lalu coba lagi.';
}
