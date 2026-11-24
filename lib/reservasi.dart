import 'checkout.dart';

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

Map<DateTime, List<T>> kelompokKunjungan<T>(
  Iterable<T> data,
  DateTime Function(T) mulai, {
  bool hariTerbaruDulu = false,
}) {
  final hasil = <DateTime, List<T>>{};
  for (final item in data) {
    (hasil[hariKunjungan(mulai(item))] ??= []).add(item);
  }
  final hari = hasil.keys.toList()
    ..sort((a, b) => hariTerbaruDulu ? b.compareTo(a) : a.compareTo(b));
  return {
    for (final tanggal in hari)
      tanggal: hasil[tanggal]!..sort((a, b) => mulai(a).compareTo(mulai(b))),
  };
}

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
    if (status != 'confirmed' || mendatang(sekarang)) {
      return labelStatusReservasi[status] ?? status;
    }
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
