import 'dart:async';

import 'package:flutter/material.dart';

import 'denteasy_ui.dart';

import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'login_page.dart';
import 'admin_page.dart';
import 'main_navigation.dart';
import 'register_page.dart';
import 'splash_page.dart';
import 'supabase_config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final pesanSetup = await inisialisasiSupabase();
  runApp(
    Myapp(
      pesanSetup: pesanSetup,
      supabase: pesanSetup == null ? Supabase.instance.client : null,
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
    authSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final supabase = widget.supabase;
    final user = pasien;
    return MaterialApp(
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
  late Future<dynamic> peran = widget.db.rpc('is_clinic_admin');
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
                  onPressed: () =>
                      setState(() => peran = widget.db.rpc('is_clinic_admin')),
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
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      return s.data == true
          ? AdminPage(db: widget.db)
          : MainNavigation(supabase: widget.db, user: widget.user);
    },
  );
}
