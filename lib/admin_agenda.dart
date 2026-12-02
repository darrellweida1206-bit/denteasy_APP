// REFERENSI
// UTS Moprog, file jadwal_page.dart, ide kalender berisi kotak tanggal yang bisa dipilih.
// https://github.com/FerdinandJustin/UTS-Moprog

import 'package:flutter/material.dart';

import 'admin_reservasi.dart';
import 'denteasy_ui.dart';
import 'model_reservasi.dart';

// Menyusun tampilan agenda tujuh hari, yaitu kalender, ringkasan status, dan daftar kunjungan per hari.
List<Widget> ringkasanAgenda(
  BuildContext context,
  List<Map<String, dynamic>> rows, {
  required DateTime awalAgenda,
  required DateTime? hariAgenda,
  required bool hanyaTinjau,
  required void Function(DateTime, DateTime?) periodeAgenda,
  required ValueChanged<DateTime?> pilihHari,
  required ValueChanged<bool> pilihTinjau,
  required Widget Function(Map<String, dynamic>) kartu,
}) {
  final now = DateTime.now();
  final akhir = awalAgenda.add(const Duration(days: 7));
  final kelompok = kelompokKunjungan(
    rows,
    (r) => DateTime.parse(r['start_at']),
  );
  final periode = {
    for (final e in kelompok.entries)
      if (!e.key.isBefore(awalAgenda) && e.key.isBefore(akhir)) e.key: e.value,
  };
  final tampilan = {
    for (final e in periode.entries)
      if (hariAgenda == null || hariAgenda == e.key) e.key: e.value,
  };
  final kunjungan = tampilan.values.expand((v) => v);
  // Kunjungan terkonfirmasi yang jamnya sudah lewat tetapi hasilnya belum dicatat.
  bool perluTinjau(Map<String, dynamic> r) =>
      r['status'] == 'confirmed' && !DateTime.parse(r['end_at']).isAfter(now);
  final untukDitinjau = kunjungan.where(perluTinjau).length;
  final jumlahPerStatus = <String, int>{};
  for (final reservasi in kunjungan) {
    final status = reservasi['status'] as String;
    jumlahPerStatus[status] = (jumlahPerStatus[status] ?? 0) + 1;
  }
  final tema = Theme.of(context);
  return [
    KalenderAgenda(
      awal: awalAgenda,
      pilihan: hariAgenda,
      jumlah: {for (final e in periode.entries) e.key: e.value.length},
      pindahPeriode: periodeAgenda,
      pilihHari: pilihHari,
    ),
    const SizedBox(height: 16),
    Text(
      hariAgenda == null
          ? 'Status dalam tujuh hari'
          : MaterialLocalizations.of(context).formatFullDate(hariAgenda),
      style: tema.textTheme.titleMedium,
    ),
    const SizedBox(height: 8),
    RingkasanStatusAgenda(jumlahPerStatus: jumlahPerStatus),
    if (untukDitinjau > 0 || hanyaTinjau) ...[
      const SizedBox(height: 4),
      CheckboxListTile(
        value: hanyaTinjau,
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        title: Text('Perlu ditinjau ($untukDitinjau)'),
        onChanged: (dipilih) => pilihTinjau(dipilih == true),
      ),
    ],
    const SizedBox(height: 16),
    if (kunjungan.isEmpty || (hanyaTinjau && untukDitinjau == 0))
      const PesanPanel(
        'Tidak ada kunjungan untuk pilihan ini.',
        ikon: Icons.event_outlined,
      ),
    for (final hari in tampilan.entries)
      if (!hanyaTinjau || hari.value.any(perluTinjau)) ...[
        if (hariAgenda == null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              MaterialLocalizations.of(context).formatFullDate(hari.key),
              style: tema.textTheme.titleMedium,
            ),
          ),
        for (final r in hari.value)
          if (!hanyaTinjau || perluTinjau(r)) kartu(r),
      ],
  ];
}

// Panel jumlah kunjungan untuk setiap status.
class RingkasanStatusAgenda extends StatelessWidget {
  const RingkasanStatusAgenda({super.key, required this.jumlahPerStatus});

  final Map<String, int> jumlahPerStatus;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);

    Widget status(String kode) {
      final (_, warna, ikon) = tampilanStatusReservasi(kode);
      final jumlah = jumlahPerStatus[kode] ?? 0;
      return Expanded(
        child: MergeSemantics(
          child: Row(
            children: [
              ExcludeSemantics(child: Icon(ikon, size: 18, color: warna)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  labelStatusReservasi[kode]!,
                  style: tema.textTheme.bodyMedium,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                '$jumlah',
                style: tema.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Panel(
      child: Column(
        children: [
          Row(
            children: [
              status('confirmed'),
              const SizedBox(width: 16),
              status('completed'),
            ],
          ),
          const Divider(height: 24),
          Row(
            children: [
              status('cancelled'),
              const SizedBox(width: 16),
              status('no_show'),
            ],
          ),
        ],
      ),
    );
  }
}

// Kalender tujuh hari berisi kotak tanggal beserta jumlah janji. Idenya dari kalender di UTS, tetapi
// kini berbentuk deretan tujuh hari.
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

  // Satu kotak hari. Kotak yang dipilih diberi warna utama.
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
        // Lebar kotak menyesuaikan layar, dan bisa digeser ke samping jika layar sempit.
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
