import 'checkout.dart';

class Reservasi {
  Reservasi.fromJson(Map<String, dynamic> data)
    : alasan = data['cancel_reason'] as String?,
      id = data['id'] as String,
      kode = data['booking_code'] as String,
      dokter = data['doctor_name'] as String,
      slot = Slot.fromJson(data),
      status = data['status'] as String,
      total = data['total_price'] as int,
      deposit = data['deposit_amount'] as int,
      sisaBayar = data['remaining_amount'] as int;

  final String? alasan;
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

  String labelStatus(DateTime sekarang) {
    if (status == 'completed') return 'Selesai';
    if (status == 'cancelled') return 'Dibatalkan';
    if (mendatang(sekarang)) return 'Terkonfirmasi';
    if (slot.selesai.isAfter(sekarang)) return 'Jadwal sedang berlangsung';
    return 'Jadwal telah berlalu';
  }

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
