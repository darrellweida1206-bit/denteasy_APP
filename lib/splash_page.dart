import 'package:flutter/material.dart';

import 'denteasy_ui.dart';

class SplashPage extends StatelessWidget {
  const SplashPage({
    super.key,
    required this.halamanDaftar,
    required this.halamanMasuk,
  });

  final Widget halamanDaftar;
  final Widget halamanMasuk;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, ukuran) => Center(
            child: DaftarHalaman(
              lebarMaksimal: 440,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: SizedBox(
                    height: (ukuran.maxHeight * .45)
                        .clamp(180.0, 360.0)
                        .toDouble(),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.asset(
                          'assets/gigi.png',
                          fit: BoxFit.cover,
                          alignment: const Alignment(0, .27),
                        ),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0xB5102A43), Color(0x00102A43)],
                              stops: [0, .65],
                            ),
                          ),
                        ),
                        const Align(
                          alignment: Alignment.topLeft,
                          child: Padding(
                            padding: EdgeInsets.all(16),
                            child: IkonDentEasy(
                              Icons.medical_services_outlined,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Text('DentEasy', style: tema.textTheme.headlineMedium),
                const SizedBox(height: 8),
                Text(
                  'Pilih perawatan gigi dan atur jadwal kunjunganmu dalam satu aplikasi.',
                  style: tema.textTheme.bodyLarge?.copyWith(
                    color: tema.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tema.colorScheme.primary,
                    foregroundColor: tema.colorScheme.onPrimary,
                  ),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => halamanDaftar),
                  ),
                  child: const Text('Mulai Sekarang'),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => halamanMasuk),
                  ),
                  child: const Text('Masuk'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
