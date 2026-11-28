import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_page.dart';
import 'notifikasi.dart';
import 'akun_page.dart';
import 'denteasy_ui.dart';
import 'main_navigation.dart';
import 'profile_page.dart';

const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

// SDK juga menerima anon key lama, berupa JWT dengan role "anon".
bool kunciPublikValid(String key) {
  if (key.startsWith('sb_publishable_')) {
    return key.length > 'sb_publishable_'.length;
  }
  final bagian = key.split('.');
  if (bagian.length != 3) return false;
  try {
    final payload = utf8.decode(
      base64Url.decode(base64Url.normalize(bagian[1])),
    );
    final data = jsonDecode(payload);
    return data is Map && data['role'] == 'anon';
  } on FormatException {
    return false;
  }
}

Future<String?> inisialisasiSupabase() async {
  final url = Uri.tryParse(supabaseUrl);
  if (url == null ||
      url.scheme != 'https' ||
      url.host.isEmpty ||
      !kunciPublikValid(supabaseKey)) {
    return 'Isi SUPABASE_URL dan SUPABASE_PUBLISHABLE_KEY sesuai README, '
        'lalu jalankan ulang aplikasi.';
  }
  try {
    await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey);
    return null;
  } catch (_) {
    return 'Inisialisasi Supabase gagal. Periksa konfigurasi di Android Studio '
        'dan jalankan ulang aplikasi.';
  }
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final persiapan = inisialisasiSupabase();
  runApp(
    FutureBuilder<String?>(
      future: persiapan,
      builder: (_, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const MaterialApp(
            debugShowCheckedModeBanner: false,
            title: 'DentEasy',
            home: _LayarPembuka(),
          );
        }
        final pesanSetup = snapshot.data;
        return Myapp(
          pesanSetup: pesanSetup,
          supabase: pesanSetup == null ? Supabase.instance.client : null,
        );
      },
    ),
  );
}

class _LayarPembuka extends StatelessWidget {
  const _LayarPembuka();

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Image.asset(
            'assets/denteasy_logo.png',
            width: 224,
            height: 224,
            fit: BoxFit.contain,
            semanticLabel: 'DentEasy',
          ),
        ),
      ),
    ),
  );
}

class Myapp extends StatefulWidget {
  const Myapp({super.key, this.pesanSetup, this.supabase});

  final String? pesanSetup;
  final SupabaseClient? supabase;

  @override
  State<Myapp> createState() => _MyappState();
}

class _MyappState extends State<Myapp> {
  final jadwal = StreamController<String>.broadcast();
  User? pasien;
  StreamSubscription<AuthState>? authSubscription;
  bool pernahMasuk = false;

  @override
  void initState() {
    super.initState();
    final auth = widget.supabase?.auth;
    pasien = auth?.currentSession?.user;
    pernahMasuk = pasien != null;
    authSubscription = auth?.onAuthStateChange.listen(
      (_) {
        if (!mounted) return;
        setState(() {
          pasien = auth.currentSession?.user;
          pernahMasuk = pernahMasuk || pasien != null;
        });
      },
      onError: (Object error, StackTrace stack) {
        // Refresh token dapat gagal saat offline. Gunakan status sesi SDK saat ini.
        if (mounted) setState(() => pasien = auth.currentSession?.user);
      },
    );
  }

  @override
  void dispose() {
    jadwal.close();
    authSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final supabase = widget.supabase;
    final user = pasien;
    return MaterialApp(
      builder: (_, child) => SinyalJadwal(aliran: jadwal, child: child!),
      // Ganti seluruh Navigator saat identitas berubah, termasuk rute checkout.
      key: ValueKey(user?.id),
      debugShowCheckedModeBanner: false,
      title: 'DentEasy',
      locale: const Locale('id'),
      supportedLocales: const [Locale('id')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: temaDentEasy(),
      home: supabase == null
          ? Scaffold(
              appBar: AppBar(title: const Text('Konfigurasi DentEasy')),
              body: SafeArea(
                child: ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    Text(widget.pesanSetup ?? 'Isi konfigurasi Supabase.'),
                  ],
                ),
              ),
            )
          : user != null
          ? GerbangPeran(key: ValueKey(user.id), db: supabase, user: user)
          : pernahMasuk
          ? LoginPage(supabase: supabase)
          : SplashPage(
              db: supabase,
              halamanDaftar: RegisterPage(supabase: supabase),
              halamanMasuk: LoginPage(supabase: supabase),
            ),
    );
  }
}

class GerbangPeran extends StatefulWidget {
  const GerbangPeran({super.key, required this.db, required this.user});
  final SupabaseClient db;
  final User user;
  @override
  State<GerbangPeran> createState() => _GerbangPeranState();
}

class _GerbangPeranState extends State<GerbangPeran> {
  late Future<String> peran = cekAkun();
  Future<String> cekAkun() async {
    if (await widget.db.rpc('is_clinic_admin') == true) return 'admin';
    if (widget.user.appMetadata['provider'] == 'google' ||
        (widget.user.appMetadata['providers'] as List? ?? []).contains(
          'google',
        )) {
      final profil = await widget.db
          .from('profiles')
          .select('full_name,phone')
          .eq('id', widget.user.id)
          .single();
      if ((profil['full_name'] as String).trim().isEmpty ||
          validasiTelepon(profil['phone']) != null) {
        return 'profil';
      }
    }
    return 'pasien';
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: peran,
    builder: (c, s) {
      if (s.hasError) {
        return Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Akses akun gagal dimuat.'),
                TextButton(
                  onPressed: () => setState(() {
                    peran = cekAkun();
                  }),
                  child: const Text('Coba lagi'),
                ),
                TextButton(
                  onPressed: () => widget.db.auth.signOut(),
                  child: const Text('Keluar'),
                ),
              ],
            ),
          ),
        );
      }
      if (!s.hasData) {
        return const _LayarPembuka();
      }
      if (s.data == 'profil') {
        return ProfilePage(
          supabase: widget.db,
          user: widget.user,
          onPengingatBerubah: () {},
          sesudahProfil: () => setState(() {
            peran = cekAkun();
          }),
        );
      }
      return s.data == 'admin'
          ? AdminPage(db: widget.db)
          : MainNavigation(supabase: widget.db, user: widget.user);
    },
  );
}
