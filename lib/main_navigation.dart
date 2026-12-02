// REFERENSI
// Praktikum Pertemuan 3, file praktikum3_improve.dart, BottomNavigationBar.
// UTS Moprog, file home_page.dart, menu bawah dan badge jumlah item pada ikon keranjang.
// https://github.com/FerdinandJustin/UTS-Moprog

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'denteasy_ui.dart';
import 'home_page.dart';
import 'keranjang_page.dart';
import 'model_reservasi.dart';
import 'profile_page.dart';
import 'notifikasi.dart';
import 'reservasi_pasien_page.dart';
import 'supabase_service.dart';

// Kerangka utama pasien dengan menu bawah Beranda, Keranjang, Reservasi, dan Akun.
class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key, required this.supabase, required this.user});

  final SupabaseClient supabase;
  final User user;

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation>
    with NotifikasiJadwal<MainNavigation> {
  int tab = 0;
  // Kotak notifikasi pasien. Setiap notifikasi baru menampilkan banner dan menyegarkan pengingat.
  @override
  late final KotakPasien kotak = KotakPasien(
    api,
    (r) {
      if (!mounted) return;
      setState(() => revisiPengingat++);
      peristiwaJadwal(r);
    },
    (id) {
      if (mounted) bukaPemberitahuan(context, kotak, id);
    },
  );
  int revisiPengingat = 0;
  // Objek layanan data yang dibagikan ke semua halaman pasien.
  late final api = SupabaseService(
    widget.supabase,
    widget.user.id,
    sesudahReservasi: () {
      if (mounted) setState(() => revisiPengingat++);
    },
  );
  List<ItemKeranjang> keranjang = [];
  bool loadingKeranjang = true;
  bool gagalKeranjang = false;
  bool sedangHapus = false;
  int permintaanKeranjang = 0;

  @override
  void initState() {
    super.initState();
    kotak.mulaiPantau();
    loadKeranjang();
  }

  // Memuat isi keranjang. Nomor permintaan dipakai supaya hasil lama tidak menimpa hasil yang lebih
  // baru.
  Future<void> loadKeranjang() async {
    if (!mounted) return;
    // Hasil lama tidak menimpa pembacaan yang dimulai setelah CRUD.
    final permintaan = ++permintaanKeranjang;
    setState(() {
      loadingKeranjang = true;
      gagalKeranjang = false;
    });
    try {
      final data = await api.loadKeranjang();
      if (mounted && permintaan == permintaanKeranjang) {
        setState(() => keranjang = data);
      }
    } catch (_) {
      if (mounted && permintaan == permintaanKeranjang) {
        setState(() {
          gagalKeranjang = true;
          keranjang = [];
        });
      }
    } finally {
      if (mounted && permintaan == permintaanKeranjang) {
        setState(() => loadingKeranjang = false);
      }
    }
  }

  // Menghapus item keranjang lalu memuat ulang keranjang.
  Future<void> hapusItem(int itemId) async {
    if (sedangHapus) return;
    setState(() => sedangHapus = true);
    try {
      await api.hapusItem(itemId);
      await loadKeranjang();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Item gagal dihapus. Periksa koneksi lalu coba lagi.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => sedangHapus = false);
    }
  }

  // Pindah menu bawah. Keranjang dimuat ulang saat dibuka.
  void gantiTab(int index) {
    setState(() => tab = index);
    if (index == 1) loadKeranjang();
  }

  @override
  Widget build(BuildContext context) {
    // Memilih halaman sesuai menu yang aktif.
    final halaman = switch (tab) {
      0 => HomePage(
        api: api,
        email: widget.user.email,
        onKeranjangBerubah: loadKeranjang,
        revisiPengingat: revisiPengingat,
        lonceng: lonceng(),
      ),
      1 => KeranjangPage(
        api: api,
        items: keranjang,
        email: widget.user.email,
        loading: loadingKeranjang,
        gagal: gagalKeranjang,
        sedangHapus: sedangHapus,
        loadKeranjang: loadKeranjang,
        hapusItem: hapusItem,
        onSelesai: () {
          if (mounted) setState(() => tab = 0);
        },
      ),
      2 => RiwayatPage(key: ValueKey(revisiPengingat), api: api),
      _ => ProfilePage(
        supabase: widget.supabase,
        user: widget.user,
        sebelumLogout: kotak.sebelumLogout,
        onPengingatBerubah: () {
          if (mounted) setState(() => revisiPengingat++);
        },
      ),
    };

    return Scaffold(
      body: halaman,
      // Menu bawah. Ikon keranjang punya badge jumlah item, seperti pada UTS.
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: garisDentEasy)),
        ),
        child: Padding(
          padding: const EdgeInsets.only(top: 1),
          child: BottomNavigationBar(
            currentIndex: tab,
            type: BottomNavigationBarType.fixed,
            onTap: gantiTab,
            items: [
              const BottomNavigationBarItem(
                icon: Icon(Icons.home),
                label: 'Beranda',
              ),
              BottomNavigationBarItem(
                icon: Badge(
                  isLabelVisible: !gagalKeranjang && keranjang.isNotEmpty,
                  label: Text('${keranjang.length}'),
                  child: const Icon(Icons.shopping_cart),
                ),
                label: 'Keranjang',
              ),
              const BottomNavigationBarItem(
                icon: Icon(Icons.calendar_month),
                label: 'Reservasi',
              ),
              const BottomNavigationBarItem(
                icon: Icon(Icons.person),
                label: 'Akun',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
