// REFERENSI
// UTS Moprog, file splash_page.dart, layar sambutan dengan tombol Daftar dan Masuk.
// https://github.com/FerdinandJustin/UTS-Moprog
// Dokumentasi Supabase Dart, pendaftaran akun dengan signUp.
// https://supabase.com/docs/reference/dart/auth-signup
// Dokumentasi Supabase Dart, masuk dengan signInWithPassword.
// https://supabase.com/docs/reference/dart/auth-signinwithpassword
// Dokumentasi Supabase, masuk dengan akun Google.
// https://supabase.com/docs/guides/auth/social-login/auth-google
// Panduan merek Google, gambar tombol Sign in with Google.
// https://developers.google.com/identity/branding-guidelines

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'denteasy_ui.dart';

// Layar sambutan dengan tombol Daftar dan Masuk, perkembangan dari SplashPage di UTS.
class SplashPage extends StatelessWidget {
  const SplashPage({
    super.key,
    required this.db,
    required this.halamanDaftar,
    required this.halamanMasuk,
  });

  final SupabaseClient db;
  final Widget halamanDaftar;
  final Widget halamanMasuk;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: LatarAutentikasi(
      db: db,
      layarMasuk: false,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, ukuran) => SingleChildScrollView(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 480,
                  minHeight: ukuran.maxHeight,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
                  child: IntrinsicHeight(
                    child: Column(
                      children: [
                        const Spacer(),
                        const SimbolDentEasy(ukuran: 76, latarPutih: true),
                        const SizedBox(height: 12),
                        const Text(
                          'DentEasy',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 36,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Healthy Smile, Brighter You',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.blue.shade100),
                        ),
                        const Spacer(flex: 2),
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: Colors.blue.shade900,
                            ),
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => halamanDaftar),
                            ),
                            child: const Text('Daftar'),
                          ),
                        ),
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const Text(
                              'Sudah punya akun?',
                              style: TextStyle(color: Colors.white),
                            ),
                            TextButton(
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                              ),
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => halamanMasuk),
                              ),
                              child: const Text(
                                'Masuk',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

// Halaman masuk dengan email dan kata sandi, atau dengan akun Google.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.supabase, this.emailAwal});

  final SupabaseClient supabase;
  final String? emailAwal;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final form = GlobalKey<FormState>();
  late final email = TextEditingController(text: widget.emailAwal);
  final password = TextEditingController();
  bool loading = false;
  String? pesanError;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  // Masuk lewat Google memakai OAuth Supabase. Pengguna diarahkan ke halaman Google lalu kembali ke
  // aplikasi.
  Future<void> masukGoogle() async {
    if (loading) return;
    setState(() {
      loading = true;
      pesanError = null;
    });
    try {
      final dibuka = await widget.supabase.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: kIsWeb
            ? Uri.base.origin
            : 'com.denteasy.app://login-callback',
        queryParams: {'prompt': 'select_account'},
      );
      if (!dibuka && mounted) {
        setState(() => pesanError = 'Halaman Google gagal dibuka.');
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => pesanError = 'Google belum dapat dihubungi. Coba lagi atau masuk dengan email.',
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  // Masuk dengan email dan kata sandi lewat Supabase Auth.
  Future<void> masuk() async {
    if (loading || !form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      loading = true;
      pesanError = null;
    });
    const gagal = 'Gagal masuk. Periksa koneksi lalu coba lagi.';
    try {
      await widget.supabase.auth.signInWithPassword(
        email: email.text.trim(),
        password: password.text,
      );
      // Myapp membuka Beranda saat Supabase mengirim sesi.
    } on AuthException catch (error) {
      if (mounted) setState(() => pesanError = pesanAuth(error, gagal));
    } catch (_) {
      if (mounted) setState(() => pesanError = gagal);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !loading,
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          title: const Row(
            children: [
              SimbolDentEasy(ukuran: 34, latarPutih: true),
              SizedBox(width: 10),
              Flexible(
                child: Text(
                  'Masuk ke DentEasy',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          titleTextStyle: Theme.of(context).appBarTheme.titleTextStyle
              ?.copyWith(color: Colors.white),
          foregroundColor: Colors.white,
          backgroundColor: Colors.transparent,
          elevation: 0,
          systemOverlayStyle: SystemUiOverlayStyle.light,
          flexibleSpace: const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x990C2945),
                  Color(0x660C2945),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
        body: GestureDetector(
          excludeFromSemantics: true,
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusScope.of(context).unfocus(),
          child: LatarAutentikasi(
            db: widget.supabase,
            layarMasuk: true,
            child: SafeArea(
              child: Align(
                alignment: const Alignment(0, .52),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Card(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Form(
                          key: form,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Center(
                                child: TextButton(
                                  onPressed: loading ? null : masukGoogle,
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.all(4),
                                    minimumSize: const Size(48, 48),
                                    shape: const StadiumBorder(),
                                  ),
                                  child: Image.asset(
                                    'assets/google_sign_in.png',
                                    width: 180,
                                    height: 40,
                                    fit: BoxFit.contain,
                                    semanticLabel: 'Sign in with Google',
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              const Center(
                                child: Text('atau masuk dengan email'),
                              ),
                              const SizedBox(height: 12),
                              if (widget.emailAwal != null) ...[
                                const PesanPanel(
                                  'Periksa kotak masuk untuk konfirmasi email, lalu masuk.',
                                  ikon: Icons.mark_email_unread_outlined,
                                ),
                                const SizedBox(height: 16),
                              ],
                              TextFormField(
                                controller: email,
                                enabled: !loading,
                                decoration: const InputDecoration(
                                  labelText: 'Email',
                                  prefixIcon: Icon(Icons.mail_outline),
                                ),
                                keyboardType: TextInputType.emailAddress,
                                autofillHints: const [AutofillHints.username],
                                textInputAction: TextInputAction.next,
                                validator: validasiEmail,
                              ),
                              const SizedBox(height: 16),
                              TextFormField(
                                controller: password,
                                enabled: !loading,
                                decoration: const InputDecoration(
                                  labelText: 'Kata sandi',
                                  prefixIcon: Icon(Icons.lock_outline),
                                ),
                                obscureText: true,
                                autofillHints: const [AutofillHints.password],
                                validator: (nilai) =>
                                    nilai == null || nilai.isEmpty
                                    ? 'Masukkan kata sandi.'
                                    : null,
                                onFieldSubmitted: (_) => masuk(),
                              ),
                              if (pesanError != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 12),
                                  child: Text(
                                    pesanError!,
                                    style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .error,
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 16),
                              FilledButton(
                                onPressed: loading ? null : masuk,
                                child: Text(
                                  loading ? 'Sedang masuk…' : 'Masuk',
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextButton(
                                onPressed: loading
                                    ? null
                                    : () {
                                        Navigator.pushReplacement(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => RegisterPage(
                                              supabase: widget.supabase,
                                            ),
                                          ),
                                        );
                                      },
                                child: const Text('Buat akun'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// Halaman pendaftaran akun pasien baru.
class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key, required this.supabase});

  final SupabaseClient supabase;

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final form = GlobalKey<FormState>();
  final nama = TextEditingController();
  final telepon = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  bool loading = false;
  String? pesanError;

  @override
  void dispose() {
    nama.dispose();
    telepon.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  void bukaLogin({String? emailAwal}) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) =>
            LoginPage(supabase: widget.supabase, emailAwal: emailAwal),
      ),
    );
  }

  // Mendaftarkan akun baru. Nama dan telepon ikut disimpan sebagai data pengguna.
  Future<void> daftar() async {
    if (loading || !form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      loading = true;
      pesanError = null;
    });
    const gagal = 'Pendaftaran gagal. Periksa koneksi atau coba lagi sebentar.';
    final emailBaru = email.text.trim();
    try {
      final hasil = await widget.supabase.auth.signUp(
        email: emailBaru,
        password: password.text,
        data: {'full_name': nama.text.trim(), 'phone': telepon.text.trim()},
      );
      if (!mounted) return;
      if (hasil.session == null) bukaLogin(emailAwal: emailBaru);
    } on AuthException catch (error) {
      if (mounted) setState(() => pesanError = pesanAuth(error, gagal));
    } catch (_) {
      if (mounted) setState(() => pesanError = gagal);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final warna = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !loading,
      child: Scaffold(
        appBar: AppBar(title: const Text('Daftar akun DentEasy')),
        body: SafeArea(
          child: Form(
            key: form,
            child: DaftarHalaman(
              lebarMaksimal: 440,
              children: [
                Center(
                  child: CircleAvatar(
                    radius: 29,
                    backgroundColor: warna.primaryContainer,
                    foregroundColor: warna.primary,
                    child: const Icon(
                      Icons.person_add_alt_1_outlined,
                      size: 29,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: nama,
                  enabled: !loading,
                  decoration: const InputDecoration(labelText: 'Nama lengkap'),
                  textInputAction: TextInputAction.next,
                  validator: validasiNama,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: telepon,
                  enabled: !loading,
                  decoration: const InputDecoration(labelText: 'No. telepon'),
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  validator: validasiTelepon,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: email,
                  enabled: !loading,
                  decoration: const InputDecoration(labelText: 'Email'),
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  validator: validasiEmail,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: password,
                  enabled: !loading,
                  decoration: const InputDecoration(labelText: 'Kata sandi'),
                  obscureText: true,
                  autofillHints: const [AutofillHints.newPassword],
                  validator: (nilai) => (nilai ?? '').length < 6
                      ? 'Gunakan minimal 6 karakter.'
                      : null,
                  onFieldSubmitted: (_) => daftar(),
                ),
                if (pesanError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      pesanError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: loading ? null : daftar,
                  child: Text(loading ? 'Mendaftarkan…' : 'Daftar'),
                ),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text('Sudah punya akun?'),
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                      onPressed: loading ? null : () => bukaLogin(),
                      child: const Text(
                        'Masuk',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Latar foto untuk layar sambutan dan layar masuk. Fotonya diatur admin, dan jika gagal dimuat dipakai
// foto bawaan.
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

  // Mengambil alamat foto dari tabel customer_images.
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
      DecoratedBox(decoration: dekorasiGradasiFoto),
      widget.child,
    ],
  );
}

// Menerjemahkan kode error Supabase Auth menjadi pesan yang mudah dipahami.
String pesanAuth(AuthException error, String pesanUmum) {
  return switch (error.code) {
    'invalid_credentials' => 'Email atau kata sandi keliru.',
    'email_not_confirmed' => 'Konfirmasi email akun sebelum masuk.',
    'user_already_exists' ||
    'email_exists' => 'Email sudah terdaftar. Silakan masuk.',
    'weak_password' => 'Gunakan kata sandi yang lebih kuat.',
    'signup_disabled' => 'Pendaftaran sedang dinonaktifkan.',
    'over_email_send_rate_limit' || 'over_request_rate_limit' =>
      'Terlalu banyak percobaan. Coba lagi sebentar.',
    _ => pesanUmum,
  };
}
