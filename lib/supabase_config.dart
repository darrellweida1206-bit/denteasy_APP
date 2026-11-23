import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

// SDK juga menerima anon key lama, berupa JWT dengan role "anon".
bool kunciPublikValid(String key) {
  if (key.startsWith('sb_publishable_')) {
    return key.length > 'sb_publishable_'.length;
  }
  final bagian = key.split('.');
  if (bagian.length != 3) return false;
  try {
    final payload = utf8.decode(
      base64Url.decode(base64Url.normalize(bagian[1])),
    );
    final data = jsonDecode(payload);
    return data is Map && data['role'] == 'anon';
  } on FormatException {
    return false;
  }
}

Future<String?> inisialisasiSupabase() async {
  final url = Uri.tryParse(supabaseUrl);
  if (url == null ||
      url.scheme != 'https' ||
      url.host.isEmpty ||
      !kunciPublikValid(supabaseKey)) {
    return 'Isi SUPABASE_URL dan SUPABASE_PUBLISHABLE_KEY sesuai README, '
        'lalu jalankan ulang aplikasi.';
  }
  try {
    await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey);
    return null;
  } catch (_) {
    return 'Inisialisasi Supabase gagal. Periksa konfigurasi di Android Studio '
        'dan jalankan ulang aplikasi.';
  }
}
