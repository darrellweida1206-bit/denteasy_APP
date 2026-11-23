import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const fotoLayarAwal = 'assets/gigi.png';
const fotoLayarMasuk = 'assets/dentist.jpg';
const fotoBawaan = {
  fotoLayarAwal: 'Pemeriksaan gigi',
  fotoLayarMasuk: 'Dokter gigi',
  'assets/scalling.png': 'Scaling',
  'assets/tambal.png': 'Tambal gigi',
  'assets/pemutihan.png': 'Pemutihan gigi',
  'assets/cabut.png': 'Cabut gigi',
  'assets/perawatan_anak.png': 'Perawatan anak',
};

bool tautanFotoValid(String foto) =>
    RegExp(r'^https://[A-Za-z0-9.-]+(:[0-9]{1,5})?/[^\s]*$').hasMatch(foto) &&
    foto.length <= 2048 &&
    Uri.tryParse(foto)?.hasAuthority == true;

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

class LatarAutentikasi extends StatefulWidget {
  const LatarAutentikasi({
    super.key,
    required this.db,
    required this.layarMasuk,
    required this.child,
  });

  final SupabaseClient db;
  final bool layarMasuk;
  final Widget child;

  @override
  State<LatarAutentikasi> createState() => _LatarAutentikasiState();
}

class _LatarAutentikasiState extends State<LatarAutentikasi> {
  String get bawaan => widget.layarMasuk ? fotoLayarMasuk : fotoLayarAwal;
  late final Future<String> foto = muatFoto();

  Future<String> muatFoto() async {
    final kolom = widget.layarMasuk ? 'login_image' : 'welcome_image';
    try {
      final data = await widget.db
          .from('customer_images')
          .select(kolom)
          .single();
      return data[kolom] as String;
    } catch (_) {
      return bawaan;
    }
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      ColoredBox(color: Colors.blue.shade900),
      FutureBuilder<String>(
        future: foto,
        builder: (context, snapshot) => FotoDentEasy(
          snapshot.data ?? bawaan,
          errorBuilder: (_, _, _) => FotoDentEasy(bawaan),
        ),
      ),
      DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.blue.withValues(alpha: .3),
              Colors.blue.shade900.withValues(alpha: .85),
            ],
          ),
        ),
      ),
      widget.child,
    ],
  );
}
