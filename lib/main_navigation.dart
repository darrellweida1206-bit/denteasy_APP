import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'denteasy_ui.dart';
import 'home_page.dart';
import 'keranjang_page.dart';
import 'model_reservasi.dart';
import 'profile_page.dart';
import 'reservasi_pasien_page.dart';
import 'supabase_service.dart';

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key, required this.supabase, required this.user});

  final SupabaseClient supabase;
  final User user;

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int tab = 0;
  int revisiPengingat = 0;
  late final api = SupabaseService(widget.supabase, widget.user.id);
  List<ItemKeranjang> keranjang = [];
  bool loadingKeranjang = true;
  bool gagalKeranjang = false;
  bool sedangHapus = false;
  int permintaanKeranjang = 0;

  @override
  void initState() {
    super.initState();
    loadKeranjang();
  }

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

  void gantiTab(int index) {
    setState(() => tab = index);
    if (index == 1) loadKeranjang();
  }

  @override
  Widget build(BuildContext context) {
    final halaman = switch (tab) {
      0 => HomePage(
        api: api,
        email: widget.user.email,
        onKeranjangBerubah: loadKeranjang,
        revisiPengingat: revisiPengingat,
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
      2 => RiwayatPage(api: api),
      _ => ProfilePage(
        supabase: widget.supabase,
        user: widget.user,
        onPengingatBerubah: () {
          if (mounted) setState(() => revisiPengingat++);
        },
      ),
    };

    return Scaffold(
      body: halaman,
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
