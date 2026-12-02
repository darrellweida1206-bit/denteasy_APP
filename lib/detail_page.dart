// REFERENSI
// UTS Moprog, file detail_page.dart, add-on yang dicentang, estimasi total, dan tombol reservasi langsung.
// https://github.com/FerdinandJustin/UTS-Moprog

import 'package:flutter/material.dart';

import 'denteasy_ui.dart';
import 'jadwal_page.dart';
import 'model_reservasi.dart';
import 'supabase_service.dart';

// Halaman detail layanan. Pasien memilih add-on, lalu reservasi langsung atau menyimpan ke keranjang.
// Halaman ini juga dipakai untuk mengedit add-on item keranjang.
class DetailPage extends StatefulWidget {
  const DetailPage({
    super.key,
    required this.api,
    required this.layanan,
    required this.email,
    required this.onKeranjangBerubah,
    this.editKeranjang = false,
  });

  final SupabaseService api;
  final Layanan layanan;
  final String? email;
  final Future<void> Function() onKeranjangBerubah;
  final bool editKeranjang;

  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  List<Addon> addons = [];
  // Kumpulan id add-on yang sedang dicentang.
  final addonDipilih = <int>{};
  bool adaDiKeranjang = false;
  bool addonTidakAktif = false;
  bool loading = true;
  bool gagalMuat = false;
  bool menyimpan = false;
  String? pesanError;
  String? pesanSukses;

  @override
  void initState() {
    super.initState();
    loadPilihan();
  }

  // Memuat add-on layanan dan pilihan yang sudah tersimpan di keranjang. Add-on lama yang sudah nonaktif
  // dibuang dari pilihan.
  Future<void> loadPilihan() async {
    setState(() {
      loading = true;
      gagalMuat = false;
      pesanError = null;
      pesanSukses = null;
    });
    try {
      final pilihan = await widget.api.loadAddon(widget.layanan.id);
      final items = await widget.api.loadKeranjang(
        layananId: widget.layanan.id,
      );
      if (!mounted) return;
      final item = items.isEmpty ? null : items.single;
      final idAddonAktif = pilihan.map((addon) => addon.id).toSet();
      final idTersimpan =
          item?.addons.map((addon) => addon.id).toSet() ?? <int>{};
      final pilihanYangMasihAktif = idTersimpan.intersection(idAddonAktif);
      setState(() {
        addons = pilihan;
        adaDiKeranjang = item != null;
        addonTidakAktif =
            item?.addonTidakAktif == true ||
            !idAddonAktif.containsAll(idTersimpan);
        addonDipilih
          ..clear()
          ..addAll(pilihanYangMasihAktif);
      });
    } catch (_) {
      if (mounted) setState(() => gagalMuat = true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  // Menyimpan layanan dan add-on terpilih ke keranjang.
  Future<void> simpanKeKeranjang() async {
    if (loading || gagalMuat || menyimpan) return;
    setState(() {
      menyimpan = true;
      pesanError = null;
      pesanSukses = null;
    });
    final perubahan = adaDiKeranjang;
    try {
      await widget.api.simpanItem(widget.layanan.id, addonDipilih.toList());
      await widget.onKeranjangBerubah();
      if (!mounted) return;
      setState(() {
        adaDiKeranjang = true;
        addonTidakAktif = false;
        pesanSukses = perubahan
            ? 'Pilihan add-on disimpan.'
            : 'Layanan ditambahkan ke keranjang.';
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => pesanError = 'Keranjang gagal disimpan. Periksa koneksi atau muat ulang pilihan.',
        );
      }
    } finally {
      if (mounted) setState(() => menyimpan = false);
    }
  }

  // Reservasi langsung, yaitu ke halaman jadwal tanpa lewat keranjang.
  void bukaJadwal(ItemKeranjang item) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => JadwalPage(
          api: widget.api,
          items: [item],
          email: widget.email,
          onPerbaruiKeranjang: widget.onKeranjangBerubah,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final layanan = widget.layanan;
    final bisaLanjut = !loading && !gagalMuat && !menyimpan;
    // Item sementara dari pilihan saat ini, dipakai untuk menghitung estimasi total.
    final item = ItemKeranjang(
      layanan: layanan,
      addons: addons.where((addon) => addonDipilih.contains(addon.id)).toList(),
    );
    final tema = Theme.of(context);

    return PopScope(
      canPop: !menyimpan,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.editKeranjang ? 'Edit add-on' : 'Detail Layanan'),
        ),
        body: SafeArea(
          bottom: false,
          child: DaftarHalaman(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  foregroundDecoration: widget.editKeranjang
                      ? null
                      : dekorasiGradasiFoto,
                  child: FotoDentEasy(
                    layanan.gambar,
                    height: 160,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => ColoredBox(
                      color: Colors.white,
                      child: SizedBox(
                        height: 96,
                        child: Icon(
                          Icons.medical_services_outlined,
                          size: 36,
                          color: widget.editKeranjang ? null : Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(layanan.nama, style: tema.textTheme.headlineSmall),
              const SizedBox(height: 6),
              Text(
                '${formattingHarga(layanan.harga)} · ${layanan.durasi} menit',
                style: tema.textTheme.titleMedium?.copyWith(
                  color: tema.colorScheme.primary,
                ),
              ),
              const SizedBox(height: 8),
              Text(layanan.deskripsi, style: tema.textTheme.bodyMedium),
              const SizedBox(height: 24),
              if (addons.isNotEmpty)
                Text('Add-on opsional', style: tema.textTheme.titleLarge),
              const SizedBox(height: 10),
              if (loading)
                const LinearProgressIndicator()
              else if (gagalMuat)
                PesanPanel(
                  'Pilihan gagal dimuat. Periksa koneksi lalu coba lagi.',
                  ikon: Icons.cloud_off_outlined,
                  aksi: TextButton(
                    onPressed: loadPilihan,
                    child: const Text('Coba lagi'),
                  ),
                )
              else ...[
                if (addonTidakAktif) ...[
                  const PesanPanel(
                    'Sebagian add-on lama sudah tidak aktif. Simpan pilihan baru untuk menghapusnya.',
                    ikon: Icons.info_outline,
                  ),
                  const SizedBox(height: 10),
                ],

                // Satu baris centang untuk setiap add-on.
                for (final addon in addons)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      color: addonDipilih.contains(addon.id)
                          ? tema.colorScheme.primaryContainer
                          : null,
                      clipBehavior: Clip.antiAlias,
                      child: CheckboxListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 2,
                        ),
                        value: addonDipilih.contains(addon.id),
                        title: Text(addon.nama),
                        subtitle: Text(formattingHarga(addon.harga)),
                        onChanged: menyimpan
                            ? null
                            : (dipilih) {
                                setState(() {
                                  pesanSukses = null;
                                  if (dipilih == true) {
                                    addonDipilih.add(addon.id);
                                  } else {
                                    addonDipilih.remove(addon.id);
                                  }
                                });
                              },
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
        // Bagian bawah halaman. Menampilkan estimasi total dan tombol aksi.
        bottomNavigationBar: AreaTindakan(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (pesanSukses != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    pesanSukses!,
                    style: const TextStyle(color: Color(0xFF12624F)),
                  ),
                ),
              if (pesanError != null) ...[
                Text(
                  pesanError!,
                  style: TextStyle(color: tema.colorScheme.error),
                ),
                TextButton(
                  onPressed: loadPilihan,
                  child: const Text('Muat ulang pilihan'),
                ),
              ],
              if (!loading && !gagalMuat) ...[
                Text(
                  'Estimasi total ${formattingHarga(item.total)} · ${layanan.durasi} menit',
                  style: tema.textTheme.titleMedium,
                ),
                const SizedBox(height: 10),
              ],
              if (!widget.editKeranjang) ...[
                FilledButton(
                  onPressed: bisaLanjut ? () => bukaJadwal(item) : null,
                  child: const Text('Reservasi langsung'),
                ),
                const SizedBox(height: 8),
              ],
              if (widget.editKeranjang)
                FilledButton(
                  onPressed: bisaLanjut ? simpanKeKeranjang : null,
                  child: Text(menyimpan ? 'Menyimpan…' : 'Simpan perubahan'),
                )
              else
                OutlinedButton(
                  onPressed: bisaLanjut ? simpanKeKeranjang : null,
                  child: Text(
                    menyimpan
                        ? 'Menyimpan…'
                        : adaDiKeranjang
                        ? 'Simpan perubahan'
                        : 'Tambah ke keranjang',
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
