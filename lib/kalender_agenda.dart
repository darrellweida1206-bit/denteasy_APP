import 'package:flutter/material.dart';

import 'checkout.dart';
import 'reservasi.dart';

class KalenderAgenda extends StatelessWidget {
  const KalenderAgenda({
    super.key,
    required this.awal,
    required this.pilihan,
    required this.jumlah,
    required this.pindahPeriode,
    required this.pilihHari,
  });

  final DateTime awal;
  final DateTime? pilihan;
  final Map<DateTime, int> jumlah;
  final void Function(DateTime, DateTime?) pindahPeriode;
  final ValueChanged<DateTime?> pilihHari;

  Widget tombolHari(
    BuildContext context,
    DateTime hari,
    double lebar,
    DateTime hariIni,
  ) {
    final tema = Theme.of(context);
    final warna = tema.colorScheme;
    final aktif = pilihan == hari;
    final warnaKeterangan = aktif ? warna.onPrimary : warna.onSurfaceVariant;
    final nama = const [
      'Sen',
      'Sel',
      'Rab',
      'Kam',
      'Jum',
      'Sab',
      'Min',
    ][hari.weekday - 1];
    final total = jumlah[hari] ?? 0;
    final deskripsi =
        '${MaterialLocalizations.of(context).formatFullDate(hari)}, $total reservasi';
    return Tooltip(
      message: deskripsi,
      excludeFromSemantics: true,
      child: Semantics(
        selected: aktif,
        label: deskripsi,
        child: SizedBox(
          width: lebar,
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
              minimumSize: const Size(0, 96),
              foregroundColor: aktif ? warna.onPrimary : warna.onSurface,
              backgroundColor: aktif ? warna.primary : warna.surface,
              side: BorderSide(
                color: hari == hariIni ? warna.primary : warna.outlineVariant,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => pilihHari(aktif ? null : hari),
            child: ExcludeSemantics(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    nama,
                    style: tema.textTheme.labelMedium?.copyWith(
                      color: warnaKeterangan,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${hari.day}',
                    style: const TextStyle(
                      fontSize: 21,
                      height: 1.1,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '$total janji',
                    textAlign: TextAlign.center,
                    style: tema.textTheme.labelSmall?.copyWith(
                      color: warnaKeterangan,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hariIni = hariKunjungan(DateTime.now());
    final akhir = awal.add(const Duration(days: 6));
    final tema = Theme.of(context);
    const jarakKotak = 8.0;
    final skalaTeks = MediaQuery.textScalerOf(context).scale(12) / 12;
    final lebarMinimum = 54 * skalaTeks.clamp(1.0, double.infinity);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Agenda kunjungan', style: tema.textTheme.titleLarge),
        const SizedBox(height: 4),
        Text('${tanggalKlinik(awal)} – ${tanggalKlinik(akhir)} WIB'),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            IconButton(
              tooltip: 'Tujuh hari sebelumnya',
              onPressed: () =>
                  pindahPeriode(awal.subtract(const Duration(days: 7)), null),
              icon: const Icon(Icons.chevron_left),
            ),
            TextButton.icon(
              onPressed: () async {
                final tanggal = await showDatePicker(
                  context: context,
                  initialDate: pilihan ?? awal,
                  firstDate: DateTime(1900),
                  lastDate: DateTime(2200),
                );
                if (!context.mounted || tanggal == null) return;
                final hari = DateTime.utc(
                  tanggal.year,
                  tanggal.month,
                  tanggal.day,
                );
                if (!hari.isBefore(awal) && !hari.isAfter(akhir)) {
                  pilihHari(hari);
                } else {
                  pindahPeriode(hari, hari);
                }
              },
              icon: const Icon(Icons.calendar_month_outlined),
              label: const Text('Pilih tanggal'),
            ),
            IconButton(
              tooltip: 'Tujuh hari berikutnya',
              onPressed: () =>
                  pindahPeriode(awal.add(const Duration(days: 7)), null),
              icon: const Icon(Icons.chevron_right),
            ),
            if (awal != hariIni)
              TextButton(
                onPressed: () => pindahPeriode(hariIni, null),
                child: const Text('Mulai hari ini'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, batas) {
            final lebar = ((batas.maxWidth - 6 * jarakKotak) / 7).clamp(
              lebarMinimum,
              double.infinity,
            );
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: jarakKotak,
                  children: [
                    for (var i = 0; i < 7; i++)
                      tombolHari(
                        context,
                        awal.add(Duration(days: i)),
                        lebar,
                        hariIni,
                      ),
                  ],
                ),
              ),
            );
          },
        ),
        if (pilihan != null) ...[
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => pilihHari(null),
              child: const Text('Tampilkan tujuh hari'),
            ),
          ),
        ],
      ],
    );
  }
}
