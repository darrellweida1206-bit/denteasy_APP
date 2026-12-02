// REFERENSI
// Praktikum Pertemuan 11, file main.dart, pengaturan ThemeData dengan ColorScheme.fromSeed.
// UTS Moprog, file ringkasan_page.dart, kotak putih pembungkus yang menjadi dasar class Panel.
// https://github.com/FerdinandJustin/UTS-Moprog
// Dokumentasi Flutter, tema aplikasi.
// https://docs.flutter.dev/cookbook/design/themes
// Dokumentasi Flutter, validasi isian form.
// https://docs.flutter.dev/cookbook/forms/validation

import 'package:flutter/material.dart';

// Warna dasar aplikasi.
const biruDentEasy = Color(0xFF1656BA);
const tintaDentEasy = Color(0xFF102A43);
const latarDentEasy = Color(0xFFF4F7FB);
const garisDentEasy = Color(0xFFDCE5F0);

const latarTidakHadir = Color(0xFFFFF3DB);
const warnaTidakHadir = Color(0xFF79500F);

// Logo simbol DentEasy, dengan pilihan latar lingkaran putih.
class SimbolDentEasy extends StatelessWidget {
  const SimbolDentEasy({
    super.key,
    required this.ukuran,
    this.latarPutih = false,
  });

  final double ukuran;
  final bool latarPutih;

  @override
  Widget build(BuildContext context) {
    final simbol = Image.asset(
      'assets/denteasy_symbol.png',
      width: ukuran,
      height: ukuran,
      fit: BoxFit.contain,
      excludeFromSemantics: true,
    );
    if (!latarPutih) return simbol;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
      ),
      // Kepala gigi terlihat lebih berat di kiri daripada gagang sikat gigi.
      child: FractionalTranslation(
        translation: const Offset(0.04, 0),
        child: simbol,
      ),
    );
  }
}

// Tema seluruh aplikasi, yaitu warna, bentuk tombol, kartu, dan kolom isian.
ThemeData temaDentEasy() {
  final warna = ColorScheme.fromSeed(
    seedColor: biruDentEasy,
    primary: biruDentEasy,
    primaryContainer: const Color(0xFFE8F1FF),
    onPrimaryContainer: const Color(0xFF173C75),
    surface: Colors.white,
    onSurface: tintaDentEasy,
    onSurfaceVariant: const Color(0xFF4A6078),
    outline: const Color(0xFF75869B),
    outlineVariant: garisDentEasy,
  );
  final tema = ThemeData(colorScheme: warna, useMaterial3: true);
  final bentuk = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(14),
  );
  final tepiInput = OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: garisDentEasy),
  );

  return tema.copyWith(
    scaffoldBackgroundColor: latarDentEasy,
    textTheme: tema.textTheme.copyWith(
      headlineMedium: tema.textTheme.headlineMedium!.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -.6,
      ),
      headlineSmall: tema.textTheme.headlineSmall!.copyWith(
        fontWeight: FontWeight.w700,
      ),
      titleLarge: tema.textTheme.titleLarge!.copyWith(
        fontWeight: FontWeight.w700,
      ),
      titleMedium: tema.textTheme.titleMedium!.copyWith(
        fontWeight: FontWeight.w700,
      ),
      bodyMedium: tema.textTheme.bodyMedium!.copyWith(height: 1.45),
    ),
    appBarTheme: AppBarThemeData(
      backgroundColor: Colors.white,
      foregroundColor: tintaDentEasy,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: 20,
      titleTextStyle: tema.textTheme.titleLarge!.copyWith(
        color: tintaDentEasy,
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: garisDentEasy),
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: tepiInput,
      enabledBorder: tepiInput,
      focusedBorder: tepiInput.copyWith(
        borderSide: const BorderSide(color: biruDentEasy, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: bentuk,
        minimumSize: const Size(0, 50),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        textStyle: tema.textTheme.labelLarge!.copyWith(
          fontWeight: FontWeight.w700,
          fontSize: 14,
        ),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        shape: bentuk,
        elevation: 0,
        minimumSize: const Size(0, 50),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        textStyle: tema.textTheme.labelLarge!.copyWith(
          fontWeight: FontWeight.w700,
          fontSize: 14,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: bentuk,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        side: const BorderSide(color: Color(0xFF9BB0C9)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
    ),
    bottomNavigationBarTheme: const BottomNavigationBarThemeData(
      backgroundColor: Colors.white,
      elevation: 0,
      selectedItemColor: biruDentEasy,
      unselectedItemColor: Color(0xFF4A6078),
      selectedLabelStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
      unselectedLabelStyle: TextStyle(fontSize: 12),
      showUnselectedLabels: true,
    ),
    dividerColor: garisDentEasy,
  );
}

// Daftar bergulir standar untuk semua halaman. Di layar lebar, isinya dibatasi dan diletakkan di tengah.
class DaftarHalaman extends StatelessWidget {
  const DaftarHalaman({
    super.key,
    required this.children,
    this.lebarMaksimal = 640,
    this.physics,
  });

  final List<Widget> children;
  final double lebarMaksimal;
  final ScrollPhysics? physics;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, ukuran) {
        // Pada layar lebar, isi tetap di tengah dan mudah dipindai.
        final tepi = ukuran.maxWidth > lebarMaksimal + 40
            ? (ukuran.maxWidth - lebarMaksimal) / 2
            : 20.0;
        return ListView(
          physics: physics,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(tepi, 20, tepi, 28),
          children: children,
        );
      },
    );
  }
}

// Kotak kartu pembungkus isi yang dipakai berulang di banyak halaman.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.color,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final Color? color;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: color,
      child: Padding(padding: padding, child: child),
    );
  }
}

// Area tombol aksi di bagian bawah halaman.
class AreaTindakan extends StatelessWidget {
  const AreaTindakan({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: garisDentEasy)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

// Panel pesan singkat berikon untuk keadaan kosong atau error, bisa diberi tombol aksi.
class PesanPanel extends StatelessWidget {
  const PesanPanel(this.teks, {super.key, required this.ikon, this.aksi});

  final String teks;
  final IconData ikon;
  final Widget? aksi;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Panel(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(ikon, color: tema.colorScheme.primary, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(teks, style: tema.textTheme.bodyMedium),
                ?aksi,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// Ikon di dalam kotak bersudut bulat berwarna biru muda.
class IkonDentEasy extends StatelessWidget {
  const IkonDentEasy(this.ikon, {super.key, this.ukuran = 42});

  final IconData ikon;
  final double ukuran;

  @override
  Widget build(BuildContext context) {
    final warna = Theme.of(context).colorScheme;
    return Container(
      width: ukuran,
      height: ukuran,
      decoration: BoxDecoration(
        color: warna.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(ikon, color: warna.primary, size: ukuran * .53),
    );
  }
}

const fotoLayarAwal = 'assets/gigi.png';
const fotoLayarMasuk = 'assets/dentist.jpg';
// Daftar foto bawaan aplikasi yang bisa dipilih admin.
const fotoBawaan = {
  fotoLayarAwal: 'Pemeriksaan gigi',
  fotoLayarMasuk: 'Dokter gigi',
  'assets/scalling.png': 'Scaling',
  'assets/tambal.png': 'Tambal gigi',
  'assets/pemutihan.png': 'Pemutihan gigi',
  'assets/cabut.png': 'Cabut gigi',
  'assets/perawatan_anak.png': 'Perawatan anak',
};

final dekorasiGradasiFoto = BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Colors.blue.withValues(alpha: .3),
      Colors.blue.shade900.withValues(alpha: .85),
    ],
  ),
);

// Mengecek apakah teks berupa tautan gambar HTTPS yang aman dipakai.
bool tautanFotoValid(String foto) =>
    RegExp(r'^https://[A-Za-z0-9.-]+(:[0-9]{1,5})?/[^\s]*$').hasMatch(foto) &&
    foto.length <= 2048 &&
    Uri.tryParse(foto)?.hasAuthority == true;

// Menampilkan foto dari internet jika berupa tautan, atau dari aset aplikasi jika bukan.
class FotoDentEasy extends StatelessWidget {
  const FotoDentEasy(
    this.foto, {
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.errorBuilder,
  });

  final String foto;
  final double? width;
  final double? height;
  final BoxFit fit;
  final ImageErrorWidgetBuilder? errorBuilder;

  @override
  Widget build(BuildContext context) => Image(
    image: tautanFotoValid(foto) ? NetworkImage(foto) : AssetImage(foto),
    width: width,
    height: height,
    fit: fit,
    errorBuilder: errorBuilder,
    excludeFromSemantics: true,
  );
}

// Fungsi validasi isian form. Mengembalikan pesan error, atau null jika isian sudah benar.
String? validasiEmail(String? nilai) {
  final email = nilai?.trim() ?? '';
  if (email.isEmpty) return 'Masukkan email.';
  if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
    return 'Format email belum valid.';
  }
  return null;
}

String? validasiNama(String? nilai) {
  if (nilai == null || nilai.trim().isEmpty) return 'Masukkan nama lengkap.';
  return null;
}

String? validasiTelepon(String? nilai) {
  final input = nilai?.trim() ?? '';
  if (input.isEmpty) return 'Masukkan nomor telepon.';
  final telepon = input.replaceAll(RegExp(r'[\s()-]'), '');
  if (!RegExp(r'^\+?[0-9]{8,15}$').hasMatch(telepon)) {
    return 'Masukkan nomor telepon dengan 8 sampai 15 angka.';
  }
  return null;
}
