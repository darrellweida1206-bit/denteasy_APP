import 'package:flutter/material.dart';

import 'denteasy_ui.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'form_pasien.dart';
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
        appBar: AppBar(title: const Text('Masuk ke DentEasy')),
        body: GestureDetector(
          excludeFromSemantics: true,
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusScope.of(context).unfocus(),
          child: DecoratedBox(
            decoration: const BoxDecoration(
              image: DecorationImage(
                image: AssetImage('assets/perawatan_anak.png'),
                fit: BoxFit.cover,
              ),
            ),
            child: SafeArea(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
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
                              Text(
                                'Masuk dengan akun pasien atau administrator.',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 20),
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
