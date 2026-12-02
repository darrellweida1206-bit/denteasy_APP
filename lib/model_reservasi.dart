// REFERENSI
// UTS Moprog, file data.dart, class Layanan dan ItemKeranjang serta fungsi totalHarga, totalDurasi, dan formattingHarga.
// https://github.com/FerdinandJustin/UTS-Moprog
// Praktikum Pertemuan 11, file song.dart, factory fromJson untuk mengubah JSON menjadi
//   objek.

import 'dart:math';

// Data satu layanan klinik. Berasal dari class Layanan di UTS, kini isinya datang dari Supabase.
class Layanan {
  const Layanan({
    required this.id,
    required this.nama,
    required this.deskripsi,
    required this.gambar,
    required this.harga,
    required this.durasi,
  });

  final int id;
  final String nama;
  final String deskripsi;
  final String gambar;
  final int harga;
  final int durasi;

  // Mengubah data JSON dari Supabase menjadi objek Layanan.
  factory Layanan.fromJson(Map<String, dynamic> json) => Layanan(
    id: json['id'] as int,
    nama: json['name'] as String,
    deskripsi: json['description'] as String,
    gambar: json['image_path'] as String,
    harga: json['price'] as int,
    durasi: json['duration_minutes'] as int,
  );
}

// Data satu add-on, yaitu tambahan opsional pada layanan.
class Addon {
  const Addon({required this.id, required this.nama, required this.harga});

  final int id;
  final String nama;
  final int harga;

  factory Addon.fromJson(Map<String, dynamic> json) => Addon(
    id: json['id'] as int,
    nama: json['name'] as String,
    harga: json['price'] as int,
  );
}

// Satu item keranjang, berisi layanan dan add-on yang dipilih.
class ItemKeranjang {
  ItemKeranjang({
    this.id,
    required this.layanan,
    required List<Addon> addons,
    this.layananAktif = true,
    this.addonTidakAktif = false,
  }) : addons = List.unmodifiable(addons);

  // Reservasi langsung belum memiliki ID baris keranjang.
  final int? id;
  final Layanan layanan;
  final List<Addon> addons;
  final bool layananAktif;
  final bool addonTidakAktif;

  // Item hanya bisa dipesan jika layanan masih aktif dan tidak ada add-on yang dinonaktifkan.
  bool get bisaDipesan => layananAktif && !addonTidakAktif;

  // Total harga item, yaitu harga layanan ditambah harga semua add-on.
  int get total {
    int harga = layanan.harga;
    for (final addon in addons) {
      harga += addon.harga;
    }
    return harga;
  }

  // Membaca satu baris keranjang beserta layanan dan add-on dari JSON.
  factory ItemKeranjang.fromJson(Map<String, dynamic> json) {
    final layanan = json['services'] as Map<String, dynamic>?;
    final addons = <Addon>[];
    final pilihan = json['cart_item_addons'] as List;
    for (final baris in pilihan) {
      final addon = baris['addons'] as Map<String, dynamic>?;
      if (addon != null) addons.add(Addon.fromJson(addon));
    }

    final relasi = layanan?['service_addons'];
    var addonTidakAktif = addons.length != pilihan.length;
    if (relasi is List) {
      final idDiLayanan = {for (final baris in relasi) baris['addon_id']};
      addonTidakAktif =
          addonTidakAktif || addons.any((a) => !idDiLayanan.contains(a.id));
    }

    // RLS menyembunyikan master yang dinonaktifkan. Baris keranjang tetap
    // ditampilkan supaya pasien bisa menghapus item atau memperbaiki add-on.
    return ItemKeranjang(
      id: json['id'] as int,
      layanan: layanan == null
          ? Layanan(
              id: json['service_id'] as int,
              nama: 'Layanan tidak tersedia',
              deskripsi: '',
              gambar: '',
              harga: 0,
              durasi: 0,
            )
          : Layanan.fromJson(layanan),
      addons: addons,
      layananAktif: layanan != null,
      addonTidakAktif: addonTidakAktif,
    );
  }
}

// Menjumlahkan total harga semua item.
int totalHarga(List<ItemKeranjang> items) {
  int hasil = 0;
  for (final item in items) {
    hasil += item.total;
  }
  return hasil;
}

// Menjumlahkan durasi semua layanan dalam menit.
int totalDurasi(List<ItemKeranjang> items) {
  int hasil = 0;
  for (final item in items) {
    hasil += item.layanan.durasi;
  }
  return hasil;
}

// Mengubah angka menjadi format rupiah, contoh 350000 menjadi Rp 350.000.
String formattingHarga(int harga) {
  String angka = harga.toString();
  String hasil = '';
  int hitung = 0;
  for (int i = angka.length - 1; i >= 0; i--) {
    hasil = angka[i] + hasil;
    hitung++;
    if (hitung % 3 == 0 && i != 0) {
      hasil = '.$hasil';
    }
  }
  return 'Rp $hasil';
}

// Timer browser memiliki batas sekitar 24,8 hari. Setelah jeda ini, layar
// memeriksa kembali jam kunjungan berdasarkan waktu yang sebenarnya.
Duration jedaPembaruanJadwal(DateTime tujuan, DateTime sekarang) {
  final sisa = tujuan.difference(sekarang);
  const maksimum = Duration(days: 24);
  if (sisa.isNegative) return Duration.zero;
  return sisa > maksimum ? maksimum : sisa;
}

// WIB selalu UTC+7. Konversi hanya untuk tampilan dan tanggal klinik.
DateTime waktuWib(DateTime waktu) =>
    waktu.toUtc().add(const Duration(hours: 7));
String duaDigit(int nilai) => nilai.toString().padLeft(2, '0');
String tanggalApi(DateTime tanggal) =>
    '${tanggal.year}-${duaDigit(tanggal.month)}-${duaDigit(tanggal.day)}';
String tanggalKlinik(DateTime tanggal) =>
    '${duaDigit(tanggal.day)}/${duaDigit(tanggal.month)}/${tanggal.year}';
String jamWib(DateTime waktu) {
  final wib = waktuWib(waktu);
  return '${duaDigit(wib.hour)}.${duaDigit(wib.minute)}';
}

// Satu rentang waktu kunjungan, dari jam mulai sampai jam selesai.
class Slot {
  const Slot(this.mulai, this.selesai);
  final DateTime mulai;
  final DateTime selesai;
  factory Slot.fromJson(Map<String, dynamic> data) => Slot(
    DateTime.parse(data['start_at'] as String).toUtc(),
    DateTime.parse(data['end_at'] as String).toUtc(),
  );
  // Pembatalan mandiri ditutup 2 jam sebelum kunjungan dimulai.
  DateTime get batasBatal => mulai.subtract(const Duration(hours: 2));
  String get aturanBatal => DateTime.now().isAfter(batasBatal)
      ? 'Pembatalan mandiri sudah ditutup. Hubungi klinik untuk bantuan.'
      : 'Batas pembatalan mandiri · ${tanggalKlinik(waktuWib(batasBatal))} pukul ${jamWib(batasBatal)} WIB';
  String get rentang => '${jamWib(mulai)}–${jamWib(selesai)} WIB';
}

// Status satu jam praktik pada layar pilih jadwal.
enum StatusSlotJadwal { tersedia, tidakTersedia, lewat, saatIni }

// Satu jam praktik beserta statusnya, yaitu tersedia, terisi, sudah lewat, atau sedang berlangsung.
class SlotJadwal {
  const SlotJadwal(this.slot, this.status);

  final Slot slot;
  final StatusSlotJadwal status;

  factory SlotJadwal.fromJson(Map<String, dynamic> data) =>
      SlotJadwal(Slot.fromJson(data), switch (data['status']) {
        'available' => StatusSlotJadwal.tersedia,
        'unavailable' => StatusSlotJadwal.tidakTersedia,
        'past' => StatusSlotJadwal.lewat,
        'current' => StatusSlotJadwal.saatIni,
        _ => throw const FormatException('Status jam tidak dikenal.'),
      });

  StatusSlotJadwal statusPada(DateTime sekarang) =>
      status == StatusSlotJadwal.saatIni || slot.mulai.isAfter(sekarang)
      ? status
      : StatusSlotJadwal.lewat;
}

// Data pesanan yang sedang diproses, yaitu layanan, dokter, dan jam yang dipilih.
class Checkout {
  Checkout({
    required List<ItemKeranjang> items,
    required this.dokterId,
    required this.namaDokter,
    required this.slot,
  }) : items = List.unmodifiable(items);
  final List<ItemKeranjang> items;
  final int dokterId;
  final String namaDokter;
  final Slot slot;
  int get total => totalHarga(items);
  int get menit => totalDurasi(items);
  // Deposit simulasi sebesar 30 persen dari total, dengan pembagian bulat.
  int get deposit => total * 3 ~/ 10;
}

// Membuat kode unik berbentuk UUID untuk satu percobaan transaksi, supaya transaksi yang diulang tidak
// tercatat dua kali.
String requestIdBaru() {
  final acak = Random.secure();
  final bytes = List.generate(16, (_) => acak.nextInt(256));
  // UUID versi 4 untuk satu percobaan konfirmasi, termasuk semua retry.
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

enum PerbaikanCheckout { jadwal, layanan }

// Teks status reservasi yang ditampilkan ke pengguna.
const labelStatusReservasi = {
  'confirmed': 'Terkonfirmasi',
  'completed': 'Selesai',
  'cancelled': 'Dibatalkan',
  'no_show': 'Tidak hadir',
};

// Tanggal kalender klinik. UTC menjaga aritmetika hari bebas dari zona perangkat.
DateTime hariKunjungan(DateTime waktu) {
  final wib = waktuWib(waktu);
  return DateTime.utc(wib.year, wib.month, wib.day);
}

// Mengelompokkan kunjungan per hari, lalu mengurutkannya berdasarkan jam.
Map<DateTime, List<T>> kelompokKunjungan<T>(
  Iterable<T> data,
  DateTime Function(T) mulai, {
  bool hariTerbaruDulu = false,
}) {
  final hasil = <DateTime, List<T>>{};
  for (final item in data) {
    final hari = hariKunjungan(mulai(item));
    hasil.putIfAbsent(hari, () => <T>[]).add(item);
  }
  final hari = hasil.keys.toList()
    ..sort((a, b) => hariTerbaruDulu ? b.compareTo(a) : a.compareTo(b));
  final terurut = <DateTime, List<T>>{};
  for (final tanggal in hari) {
    final kunjungan = hasil[tanggal]!;
    kunjungan.sort((a, b) => mulai(a).compareTo(mulai(b)));
    terurut[tanggal] = kunjungan;
  }
  return terurut;
}

// Data satu reservasi yang diterima dari Supabase.
class Reservasi {
  Reservasi.fromJson(Map<String, dynamic> data)
    : versi = data['schedule_version'] as int?,
      ubahMandiriTerpakai = data['patient_reschedule_used'] as bool?,
      alasan = data['cancel_reason'] as String?,
      id = data['id'] as String,
      kode = data['booking_code'] as String,
      dokter = data['doctor_name'] as String,
      slot = Slot.fromJson(data),
      status = data['status'] as String,
      total = data['total_price'] as int,
      deposit = data['deposit_amount'] as int,
      sisaBayar = data['remaining_amount'] as int;

  final String? alasan;
  final int? versi;
  final bool? ubahMandiriTerpakai;
  // Reservasi bisa dibatalkan selama masih terkonfirmasi dan belum lewat batas pembatalan.
  bool dapatBatal(DateTime now) =>
      status == 'confirmed' && !now.isAfter(slot.batasBatal);
  final String id;
  final String kode;
  final String dokter;
  final Slot slot;
  final String status;
  final int total;
  final int deposit;
  final int sisaBayar;

  String get jadwal =>
      '${tanggalKlinik(waktuWib(slot.mulai))} · ${slot.rentang}';
  bool mendatang(DateTime sekarang) =>
      status == 'confirmed' && slot.mulai.isAfter(sekarang);

  // Teks status yang menyesuaikan waktu, misalnya sedang berlangsung atau sudah berlalu.
  String labelStatus(DateTime sekarang) {
    // Waktu membedakan jadwal terkonfirmasi. Hasil akhir berasal dari klinik.
    if (status != 'confirmed') {
      return labelStatusReservasi[status] ?? status;
    }
    if (slot.mulai.isAfter(sekarang)) return labelStatusReservasi['confirmed']!;
    if (slot.selesai.isAfter(sekarang)) return 'Jadwal sedang berlangsung';
    return 'Jadwal telah berlalu';
  }

  // Menghitung kapan tampilan status akan berubah, dipakai untuk menjadwalkan pembaruan layar.
  DateTime? perubahanStatusBerikutnya(DateTime sekarang) {
    if (status != 'confirmed') return null;
    if (!sekarang.isAfter(slot.batasBatal)) {
      return slot.batasBatal.add(const Duration(milliseconds: 1));
    }
    if (slot.mulai.isAfter(sekarang)) return slot.mulai;
    if (slot.selesai.isAfter(sekarang)) return slot.selesai;
    return null;
  }
}

// Reservasi lengkap beserta daftar layanan dan metode pembayaran.
class RincianReservasi {
  RincianReservasi.fromJson(Map<String, dynamic> data)
    : reservasi = Reservasi.fromJson(data),
      items = (data['reservation_items'] as List).cast<Map<String, dynamic>>(),
      metode =
          (data['payments'] as Map<String, dynamic>?)?['method'] as String?;

  final Reservasi reservasi;
  final List<Map<String, dynamic>> items;
  final String? metode;
}
