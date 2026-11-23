import 'package:supabase_flutter/supabase_flutter.dart';

String? validasiEmail(String? nilai) {
  final email = nilai?.trim() ?? '';
  if (email.isEmpty) return 'Masukkan email.';
  if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
    return 'Format email belum valid.';
  }
  return null;
}

String? validasiNama(String? nilai) {
  if (nilai == null || nilai.trim().isEmpty) return 'Masukkan nama lengkap.';
  return null;
}

String? validasiTelepon(String? nilai) {
  final input = nilai?.trim() ?? '';
  if (input.isEmpty) return 'Masukkan nomor telepon.';
  final telepon = input.replaceAll(RegExp(r'[\s()-]'), '');
  if (!RegExp(r'^\+?[0-9]{8,15}$').hasMatch(telepon)) {
    return 'Masukkan nomor telepon dengan 8 sampai 15 angka.';
  }
  return null;
}

String pesanAuth(AuthException error, String pesanUmum) {
  return switch (error.code) {
    'invalid_credentials' => 'Email atau kata sandi keliru.',
    'email_not_confirmed' => 'Konfirmasi email akun sebelum masuk.',
    'user_already_exists' ||
    'email_exists' => 'Email sudah terdaftar. Silakan masuk.',
    'weak_password' => 'Gunakan kata sandi yang lebih kuat.',
    'signup_disabled' => 'Pendaftaran sedang dinonaktifkan.',
    'over_email_send_rate_limit' || 'over_request_rate_limit' =>
      'Terlalu banyak percobaan. Coba lagi sebentar.',
    _ => pesanUmum,
  };
}
