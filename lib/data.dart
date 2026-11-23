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

  factory Layanan.fromJson(Map<String, dynamic> json) => Layanan(
    id: json['id'] as int,
    nama: json['name'] as String,
    deskripsi: json['description'] as String,
    gambar: json['image_path'] as String,
    harga: json['price'] as int,
    durasi: json['duration_minutes'] as int,
  );
}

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

  bool get bisaDipesan => layananAktif && !addonTidakAktif;

  int get total {
    int harga = layanan.harga;
    for (final addon in addons) {
      harga += addon.harga;
    }
    return harga;
  }

  factory ItemKeranjang.fromJson(Map<String, dynamic> json) {
    final layanan = json['services'] as Map<String, dynamic>?;
    final addons = <Addon>[];
    final pilihan = json['cart_item_addons'] as List;
    for (final baris in pilihan) {
      final addon = baris['addons'] as Map<String, dynamic>?;
      if (addon != null) addons.add(Addon.fromJson(addon));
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
      addonTidakAktif:
          addons.length != pilihan.length ||
          (layanan?['service_addons'] is List &&
              addons.any(
                (a) => !(layanan!['service_addons'] as List).any(
                  (r) => r['addon_id'] == a.id,
                ),
              )),
    );
  }
}

int totalHarga(List<ItemKeranjang> items) {
  int hasil = 0;
  for (final item in items) {
    hasil += item.total;
  }
  return hasil;
}

int totalDurasi(List<ItemKeranjang> items) {
  int hasil = 0;
  for (final item in items) {
    hasil += item.layanan.durasi;
  }
  return hasil;
}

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
