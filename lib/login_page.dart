import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'denteasy_ui.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'form_pasien.dart';
import 'foto_denteasy.dart';
import 'register_page.dart';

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
          title: const Text('Masuk ke DentEasy'),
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
