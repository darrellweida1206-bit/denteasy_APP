import 'package:supabase_flutter/supabase_flutter.dart';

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
