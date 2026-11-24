import 'package:flutter/material.dart';

import 'denteasy_ui.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'form_pasien.dart';
import 'login_page.dart';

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
