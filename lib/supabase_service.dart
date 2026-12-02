// REFERENSI
// Dokumentasi Supabase Dart, membaca data dengan select.
// https://supabase.com/docs/reference/dart/select
// Dokumentasi Supabase Dart, memanggil fungsi database dengan rpc.
// https://supabase.com/docs/reference/dart/rpc
// Praktikum Pertemuan 11, file main.dart, pengambilan data dengan async await dan timeout.

import 'package:supabase_flutter/supabase_flutter.dart';

import 'model_reservasi.dart';

// Semua pembacaan dan penulisan data ke Supabase dikumpulkan di sini, supaya halaman tidak mengakses
// database langsung.
class SupabaseService {
  const SupabaseService(this.supabase, this.userId, {this.sesudahReservasi});
  final void Function()? sesudahReservasi;

  final SupabaseClient supabase;
  final String userId;

  // Daftar kolom yang diambil dari tiap tabel, supaya query tidak mengambil data berlebih.
  static const kolomLayanan =
      'id,name,description,image_path,price,duration_minutes';
  static const kolomAddon = 'id,name,price';
  static const kolomReservasi =
      'id,booking_code,doctor_name,start_at,end_at,status,total_price,deposit_amount,remaining_amount,cancel_reason';

  // Mengambil layanan yang aktif lalu mengubah tiap baris JSON menjadi objek Layanan.
  Future<List<Layanan>> loadLayanan() async {
    final data = await supabase
        .from('services')
        .select(kolomLayanan)
        .eq('is_active', true)
        .order('id');
    return data.map(Layanan.fromJson).toList();
  }

  // Mengambil add-on aktif yang tersedia untuk satu layanan.
  Future<List<Addon>> loadAddon(int layananId) async {
    final data = await supabase
        .from('addons')
        .select('$kolomAddon,service_addons!inner(service_id)')
        .eq('service_addons.service_id', layananId)
        .eq('is_active', true)
        .order('id');
    return data.map(Addon.fromJson).toList();
  }

  // Mengambil isi keranjang milik pengguna beserta layanan dan add-on yang dipilih.
  Future<List<ItemKeranjang>> loadKeranjang({int? layananId}) async {
    final query = supabase
        .from('cart_items')
        .select(
          'id,service_id,services($kolomLayanan,service_addons(addon_id)),cart_item_addons(addons($kolomAddon))',
        )
        .eq('user_id', userId);
    final data =
        await (layananId == null ? query : query.eq('service_id', layananId))
            .order('id');
    return data.map(ItemKeranjang.fromJson).toList();
  }

  // Menyimpan item keranjang lewat fungsi database save_cart_item. Dibatalkan jika akun yang login sudah
  // berganti.
  Future<void> simpanItem(int layananId, List<int> addonIds) async {
    if (supabase.auth.currentUser?.id != userId) {
      throw StateError('Sesi sudah berubah.');
    }
    await supabase.rpc(
      'save_cart_item',
      params: {'p_service_id': layananId, 'p_addon_ids': addonIds},
    );
  }

  // Menghapus satu item keranjang milik pengguna.
  Future<void> hapusItem(int itemId) async {
    await supabase
        .from('cart_items')
        .delete()
        .eq('id', itemId)
        .eq('user_id', userId);
  }

  // Mencari dokter yang bisa menangani semua layanan yang dipilih.
  Future<List<Map<String, dynamic>>> loadDokter(
    List<ItemKeranjang> items,
  ) async {
    final hasil = await supabase.rpc(
      'available_doctors',
      params: {'p_services': items.map((i) => i.layanan.id).toList()},
    );
    return List<Map<String, dynamic>>.from(hasil);
  }

  // Mengambil jam praktik dokter pada satu tanggal. Jika fungsi tampilan jadwal belum ada di database,
  // dipakai fungsi lama yang hanya mengembalikan jam tersedia.
  Future<List<SlotJadwal>> loadJadwal(
    int dokterId,
    DateTime tanggal,
    int menit,
  ) async {
    final params = {
      'p_doctor_id': dokterId,
      'p_date': tanggalApi(tanggal),
      'p_duration_minutes': menit,
    };
    try {
      final data = await supabase.rpc('get_schedule_slots', params: params);
      return (data as List)
          .cast<Map<String, dynamic>>()
          .map(SlotJadwal.fromJson)
          .toList();
    } on PostgrestException catch (error) {
      if (error.code != 'PGRST202') rethrow;
      // Jadwal tetap bisa dipakai sebelum migrasi tampilan dipasang.
      final data = await supabase.rpc('get_available_slots', params: params);
      return (data as List)
          .cast<Map<String, dynamic>>()
          .map(
            (row) => SlotJadwal(Slot.fromJson(row), StatusSlotJadwal.tersedia),
          )
          .toList();
    }
  }

  Future<Map<String, dynamic>> loadProfilPesanan() async {
    final profil = await supabase
        .from('profiles')
        .select('full_name,phone')
        .eq('id', userId)
        .single();
    return profil;
  }

  // Mengambil reservasi terdekat untuk pengingat di Beranda, hanya jika pengguna mengaktifkan pengingat.
  Future<Reservasi?> loadPengingat() async {
    final profil = await supabase
        .from('profiles')
        .select('show_appointment_reminder')
        .eq('id', userId)
        .single();
    if (profil['show_appointment_reminder'] != true) return null;
    final row = await supabase
        .from('reservations')
        .select(kolomReservasi)
        .eq('user_id', userId)
        .eq('status', 'confirmed')
        .gt('start_at', DateTime.now().toUtc().toIso8601String())
        .order('start_at', ascending: true)
        .limit(1)
        .maybeSingle();
    return row == null ? null : Reservasi.fromJson(row);
  }

  // Mengambil seluruh riwayat reservasi, 100 baris per putaran sampai habis.
  Future<List<Reservasi>> loadRiwayat() async {
    const ukuranHalaman = 100;
    final hasil = <Reservasi>[];
    for (int awal = 0; ; awal += ukuranHalaman) {
      final rows = await supabase
          .from('reservations')
          .select(kolomReservasi)
          .eq('user_id', userId)
          .order('start_at', ascending: true)
          .order('id')
          .range(awal, awal + ukuranHalaman - 1);
      hasil.addAll(rows.map(Reservasi.fromJson));
      if (rows.length < ukuranHalaman) return hasil;
    }
  }

  // Mengambil satu reservasi lengkap dengan layanan, add-on, dan metode pembayarannya.
  Future<RincianReservasi?> loadRincianReservasi(String id) async {
    final row = await supabase
        .from('reservations')
        .select(
          '*,reservation_items(service_id,service_name,unit_price,duration_minutes,line_total,'
          'reservation_item_addons(addon_id,addon_name,price)),payments(method)',
        )
        .eq('user_id', userId)
        .eq('id', id)
        .maybeSingle();
    return row == null ? null : RincianReservasi.fromJson(row);
  }

  // Membatalkan reservasi. Dibatasi 25 detik supaya layar tidak menunggu terlalu lama.
  Future<void> batalkanReservasi(String id, [int? versi]) async {
    if (supabase.auth.currentUser?.id != userId) {
      throw StateError('Sesi sudah berubah.');
    }
    await supabase
        .rpc(
          versi == null ? 'cancel_reservation' : 'cancel_visit_version',
          params: versi == null
              ? {'p_reservation_id': id}
              : {'p_id': id, 'p_version': versi},
        )
        .timeout(const Duration(seconds: 25));
  }

  // Membuat reservasi dari hasil checkout lewat fungsi database create_reservation. Kode requestId
  // mencegah reservasi ganda jika pengguna mengulang karena koneksi putus.
  Future<Map<String, dynamic>> buatReservasi(
    Checkout pesanan,
    String metode,
    String requestId,
  ) async {
    if (supabase.auth.currentUser?.id != userId) {
      throw StateError('Sesi sudah berubah.');
    }
    final hasil = await supabase
        .rpc(
          'create_reservation',
          params: {
            'p_request_id': requestId,
            'p_doctor_id': pesanan.dokterId,
            'p_start_at': pesanan.slot.mulai.toUtc().toIso8601String(),
            'p_method': metode,
            'p_expected_total': pesanan.total,
            'p_expected_minutes': pesanan.menit,
            'p_from_cart': pesanan.items.first.id != null,
            'p_items': [
              for (final item in pesanan.items)
                {
                  'service_id': item.layanan.id,
                  'addon_ids': item.addons.map((a) => a.id).toList(),
                  if (item.id != null) 'cart_item_id': item.id,
                },
            ],
          },
        )
        .single()
        .timeout(const Duration(seconds: 25));
    return hasil;
  }
}
