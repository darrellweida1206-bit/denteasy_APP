import 'dart:math';

import 'data.dart';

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

class Slot {
  const Slot(this.mulai, this.selesai);
  final DateTime mulai;
  final DateTime selesai;
  factory Slot.fromJson(Map<String, dynamic> data) => Slot(
    DateTime.parse(data['start_at'] as String).toUtc(),
    DateTime.parse(data['end_at'] as String).toUtc(),
  );
  DateTime get batasBatal => mulai.subtract(const Duration(hours: 2));
  String get aturanBatal => DateTime.now().isAfter(batasBatal)
      ? 'Pembatalan mandiri sudah ditutup. Hubungi klinik untuk bantuan.'
      : 'Batas pembatalan mandiri · ${tanggalKlinik(waktuWib(batasBatal))} pukul ${jamWib(batasBatal)} WIB';
  String get rentang => '${jamWib(mulai)}–${jamWib(selesai)} WIB';
}

enum StatusSlotJadwal { tersedia, tidakTersedia, lewat }

class SlotJadwal {
  const SlotJadwal(this.slot, this.status);

  final Slot slot;
  final StatusSlotJadwal status;

  factory SlotJadwal.fromJson(Map<String, dynamic> data) =>
      SlotJadwal(Slot.fromJson(data), switch (data['status']) {
        'available' => StatusSlotJadwal.tersedia,
        'unavailable' => StatusSlotJadwal.tidakTersedia,
        'past' => StatusSlotJadwal.lewat,
        _ => throw const FormatException('Status jam tidak dikenal.'),
      });

  StatusSlotJadwal statusPada(DateTime sekarang) =>
      slot.mulai.isAfter(sekarang) ? status : StatusSlotJadwal.lewat;
}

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
  int get deposit => total * 3 ~/ 10;
}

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
