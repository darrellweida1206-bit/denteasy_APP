import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'bantuan_page.dart';

import 'denteasy_ui.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({
    super.key,
    required this.supabase,
    required this.user,
    required this.onPengingatBerubah,
    this.sesudahProfil,
    this.sebelumLogout,
  });

  final SupabaseClient supabase;
  final User user;
  final VoidCallback onPengingatBerubah;
  final VoidCallback? sesudahProfil;
  final Future<void> Function()? sebelumLogout;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final form = GlobalKey<FormState>();
  final nama = TextEditingController();
  final telepon = TextEditingController();
  bool pengingat = true;
  bool loading = true;
  bool profilTersedia = false;
  bool menyimpan = false;
  bool keluar = false;
  String? pesanError;
  String? pesanSukses;

  @override
  void initState() {
    super.initState();
    loadProfil();
  }

  @override
  void dispose() {
    nama.dispose();
    telepon.dispose();
    super.dispose();
  }

  Future<void> loadProfil() async {
    setState(() {
      loading = true;
      pesanError = null;
    });
    try {
      final profil = await widget.supabase
          .from('profiles')
          .select('full_name, phone, show_appointment_reminder')
          .eq('id', widget.user.id)
          .maybeSingle();
      if (!mounted) return;
      if (profil == null) {
        setState(
          () => pesanError =
              'Profil belum tersedia. Periksa pemasangan skema DentEasy.',
        );
        return;
      }
      nama.text = profil['full_name'] as String;
      telepon.text = profil['phone'] as String;
      setState(() {
        profilTersedia = true;
        pengingat = profil['show_appointment_reminder'] as bool;
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => pesanError =
              'Profil gagal dimuat. Periksa koneksi lalu coba lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> simpanProfil(Map<String, dynamic> perubahan) async {
    if (menyimpan || keluar) return;
    final onPengingatBerubah = widget.onPengingatBerubah;
    final ubahPengingat = perubahan.containsKey('show_appointment_reminder');
    setState(() {
      menyimpan = true;
      pesanError = null;
      pesanSukses = null;
    });
    try {
      final hasil = await widget.supabase
          .from('profiles')
          .update(perubahan)
          .eq('id', widget.user.id)
          .select('show_appointment_reminder')
          .single();
      if (ubahPengingat) onPengingatBerubah();
      if (!ubahPengingat && mounted) widget.sesudahProfil?.call();
      if (!mounted) return;
      setState(() {
        pengingat = hasil['show_appointment_reminder'] as bool;
        pesanSukses = ubahPengingat
            ? 'Pengaturan pengingat disimpan.'
            : 'Profil disimpan.';
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => pesanError =
              'Perubahan gagal disimpan. Periksa koneksi lalu coba lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => menyimpan = false);
    }
  }

  Future<void> logout() async {
    if (keluar || menyimpan) return;
    setState(() {
      keluar = true;
      pesanError = null;
      pesanSukses = null;
    });
    try {
      await widget.sebelumLogout?.call();
      await widget.supabase.auth.signOut();
    } catch (_) {
      if (mounted) {
        setState(() => pesanError = 'Gagal keluar. Silakan coba lagi.');
      }
    } finally {
      if (mounted) setState(() => keluar = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sibuk = menyimpan || keluar;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.sesudahProfil == null ? 'Akun Saya' : 'Lengkapi profil pasien',
        ),
      ),
      body: SafeArea(
        child: Form(
          key: form,
          child: DaftarHalaman(
            lebarMaksimal: 520,
            children: [
              Panel(
                color: Theme.of(context).colorScheme.primaryContainer,
                child: Row(
                  children: [
                    const CircleAvatar(child: Icon(Icons.person_outline)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Email akun',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(widget.user.email ?? '—'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (loading) const LinearProgressIndicator(),
              if (profilTersedia) ...[
                Text(
                  'Profil pasien',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: nama,
                  enabled: !sibuk,
                  decoration: const InputDecoration(labelText: 'Nama lengkap'),
                  textInputAction: TextInputAction.next,
                  validator: validasiNama,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: telepon,
                  enabled: !sibuk,
                  decoration: const InputDecoration(labelText: 'No. telepon'),
                  keyboardType: TextInputType.phone,
                  validator: validasiTelepon,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: sibuk
                      ? null
                      : () {
                          if (!form.currentState!.validate()) return;
                          FocusScope.of(context).unfocus();
                          simpanProfil({
                            'full_name': nama.text.trim(),
                            'phone': telepon.text.trim(),
                          });
                        },
                  child: const Text('Simpan profil'),
                ),
                const SizedBox(height: 24),
                Text(
                  'Preferensi',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 10),
                Panel(
                  child: MergeSemantics(
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Tampilkan pengingat reservasi di Beranda',
                          ),
                        ),
                        const SizedBox(width: 12),
                        Switch(
                          value: pengingat,
                          onChanged: sibuk
                              ? null
                              : (nilai) => simpanProfil({
                                  'show_appointment_reminder': nilai,
                                }),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (sibuk) const LinearProgressIndicator(),
              if (pesanSukses != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    pesanSukses!,
                    style: const TextStyle(color: Color(0xFF12624F)),
                  ),
                ),
              if (pesanError != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    pesanError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if (!loading && !profilTersedia)
                TextButton(
                  onPressed: keluar ? null : loadProfil,
                  child: const Text('Coba lagi'),
                ),
              const SizedBox(height: 16),
              TextButton.icon(
                onPressed: sibuk
                    ? null
                    : () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const BantuanPage()),
                      ),
                icon: const Icon(Icons.help_outline),
                label: const Text('Bantuan'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                onPressed: sibuk ? null : logout,
                child: Text(keluar ? 'Sedang keluar…' : 'Keluar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
