import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'foto_denteasy.dart';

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
                        const Icon(
                          Icons.local_hospital,
                          size: 56,
                          color: Colors.white,
                        ),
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
                        TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => halamanMasuk),
                          ),
                          child: const Text.rich(
                            TextSpan(
                              text: 'Sudah punya akun? ',
                              style: TextStyle(fontWeight: FontWeight.normal),
                              children: [
                                TextSpan(
                                  text: 'Masuk',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                            textAlign: TextAlign.center,
                          ),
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
