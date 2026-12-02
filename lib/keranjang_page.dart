// REFERENSI
// UTS Moprog, file keranjang_page.dart, daftar kartu item keranjang dan total harga di bagian bawah.
// https://github.com/FerdinandJustin/UTS-Moprog

import 'package:flutter/material.dart';

import 'denteasy_ui.dart';
import 'detail_page.dart';
import 'jadwal_page.dart';
import 'model_reservasi.dart';
import 'supabase_service.dart';

// Halaman keranjang. Pasien memilih item, mengedit add-on, menghapus, lalu lanjut memilih jadwal.
class KeranjangPage extends StatefulWidget {
  const KeranjangPage({
    super.key,
    required this.api,
    required this.email,
    required this.items,
    required this.loading,
    required this.gagal,
    required this.sedangHapus,
    required this.loadKeranjang,
    required this.hapusItem,
    required this.onSelesai,
  });

  final SupabaseService api;
  final String? email;
  final List<ItemKeranjang> items;
  final bool loading;
  final bool gagal;
  final bool sedangHapus;
  final Future<void> Function() loadKeranjang;
  final Future<void> Function(int) hapusItem;
  final VoidCallback onSelesai;

  @override
  State<KeranjangPage> createState() => _KeranjangPageState();
}

class _KeranjangPageState extends State<KeranjangPage> {
  // Id item yang tidak dicentang. Item lain dianggap terpilih.
  final dilewati = <int>{};
  bool itemDipilih(ItemKeranjang item) =>
      item.bisaDipesan && !dilewati.contains(item.id);

  void editItem(BuildContext context, ItemKeranjang item) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DetailPage(
          api: widget.api,
          layanan: item.layanan,
          email: widget.email,
          onKeranjangBerubah: widget.loadKeranjang,
          editKeranjang: true,
        ),
      ),
    );
  }

  // Dialog konfirmasi sebelum item dihapus.
  Future<void> konfirmasiHapus(BuildContext context, ItemKeranjang item) async {
    final setuju = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus dari keranjang?'),
        content: Text(item.layanan.nama),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (setuju == true && context.mounted) await widget.hapusItem(item.id!);
  }

  // Satu kartu item keranjang berisi centang, foto, add-on, harga, serta tombol edit dan hapus.
  Widget kartuItem(BuildContext context, ItemKeranjang item) {
    final layanan = item.layanan;
    final tema = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Checkbox(
                      semanticLabel: 'Pilih ${layanan.nama}',
                      value: itemDipilih(item),
                      onChanged: !item.bisaDipesan
                          ? null
                          : (v) => setState(() {
                              if (v == true) {
                                dilewati.remove(item.id);
                              } else {
                                dilewati.add(item.id!);
                              }
                            }),
                    ),
                    if (item.layananAktif) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: FotoDentEasy(
                          layanan.gambar,
                          width: 56,
                          height: 56,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox(
                            width: 56,
                            height: 56,
                            child: Icon(Icons.medical_services_outlined),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                  ],
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(layanan.nama, style: tema.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      if (item.layananAktif) ...[
                        Text(
                          item.addons.isEmpty
                              ? 'Tanpa add-on'
                              : item.addons
                                    .map((addon) => addon.nama)
                                    .join(', '),
                        ),
                        if (item.addonTidakAktif)
                          const Text(
                            'Pilihan add-on telah berubah. Edit add-on untuk memesan layanan ini.',
                          )
                        else
                          Text(
                            '${formattingHarga(item.total)} · ${layanan.durasi} menit',
                          ),
                      ] else
                        const Text('Layanan ini sudah tidak tersedia.'),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 18),
            OverflowBar(
              alignment: MainAxisAlignment.end,
              spacing: 8,
              children: [
                if (item.layananAktif)
                  TextButton.icon(
                    onPressed: widget.sedangHapus
                        ? null
                        : () => editItem(context, item),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Edit add-on'),
                  ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: tema.colorScheme.error,
                  ),
                  onPressed: widget.sedangHapus
                      ? null
                      : () => konfirmasiHapus(context, item),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Hapus'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Daftar item yang terpilih untuk dipesan.
    final pilihan = widget.items.where(itemDipilih).toList();
    final bisaDipesan = !widget.loading && !widget.gagal && pilihan.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Keranjang'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang keranjang',
            onPressed: widget.loading || widget.sedangHapus
                ? null
                : widget.loadKeranjang,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: widget.loadKeranjang,
          child: DaftarHalaman(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              if (!widget.loading && !widget.gagal && widget.items.isNotEmpty)
                // Centang untuk memilih semua item sekaligus.
                CheckboxListTile(
                  title: const Text('Pilih semua'),
                  value:
                      pilihan.isNotEmpty &&
                      pilihan.length ==
                          widget.items.where((i) => i.bisaDipesan).length,
                  onChanged: (v) => setState(() {
                    dilewati.clear();
                    if (v != true) {
                      dilewati.addAll(widget.items.map((i) => i.id!));
                    }
                  }),
                ),
              if (widget.loading || widget.sedangHapus)
                const LinearProgressIndicator(),
              if (widget.loading)
                const Text('Memuat keranjang…')
              else if (widget.gagal) ...[
                const Text(
                  'Keranjang gagal dimuat. Periksa koneksi lalu coba lagi.',
                ),
                TextButton(
                  onPressed: widget.loadKeranjang,
                  child: const Text('Coba lagi'),
                ),
              ] else if (widget.items.isEmpty)
                const PesanPanel(
                  'Keranjang masih kosong.',
                  ikon: Icons.shopping_cart_outlined,
                )
              else
                for (final item in widget.items) kartuItem(context, item),
            ],
          ),
        ),
      ),
      // Ringkasan total dan tombol Pilih Jadwal. Hanya muncul jika keranjang berisi.
      bottomNavigationBar:
          !widget.loading && !widget.gagal && widget.items.isNotEmpty
          ? AreaTindakan(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('${pilihan.length} layanan dipilih'),
                  if (bisaDipesan)
                    Text(
                      'Estimasi total ${formattingHarga(totalHarga(pilihan))} · ${totalDurasi(pilihan)} menit',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  const SizedBox(height: 10),
                  FilledButton(
                    onPressed: !bisaDipesan || widget.sedangHapus
                        ? null
                        : () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => JadwalPage(
                                  api: widget.api,
                                  onPerbaruiKeranjang: widget.loadKeranjang,
                                  items: List.unmodifiable(pilihan),
                                  email: widget.email,
                                  onSelesai: widget.onSelesai,
                                ),
                              ),
                            );
                          },
                    child: const Text('Pilih Jadwal'),
                  ),
                ],
              ),
            )
          : null,
    );
  }
}
