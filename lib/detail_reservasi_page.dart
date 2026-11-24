import 'dart:async';

import 'package:flutter/material.dart';

import 'denteasy_ui.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'data.dart';
import 'bantuan_page.dart';
import 'reservasi.dart';
import 'supabase_service.dart';

class DetailReservasiPage extends StatefulWidget {
  const DetailReservasiPage({super.key, required this.api, required this.id});

  final SupabaseService api;
  final String id;

  @override
  State<DetailReservasiPage> createState() => _DetailReservasiPageState();
}

class _DetailReservasiPageState extends State<DetailReservasiPage> {
  late Future<RincianReservasi?> rincian;
  bool sedangBatal = false;
  String? pesan;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    rincian = loadDetail();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<RincianReservasi?> loadDetail() async {
    timer?.cancel();
    final hasil = await widget.api.loadRincianReservasi(widget.id);
    if (mounted && hasil != null) jadwalkanStatus(hasil.reservasi);
    return hasil;
  }

  void jadwalkanStatus(Reservasi data) {
    final sekarang = DateTime.now();
    final berikutnya = data.perubahanStatusBerikutnya(sekarang);
    if (berikutnya == null) return;
    timer = Timer(berikutnya.difference(sekarang), () {
      setState(() {});
      jadwalkanStatus(data);
    });
  }

  Future<void> konfirmasiPembatalan(Reservasi data) async {
    if (sedangBatal || !data.dapatBatal(DateTime.now())) {
      return;
    }
    final setuju = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Batalkan reservasi?'),
        content: Text(
          '${data.kode}\n${data.jadwal}\n\n'
          'Slot akan dilepas. Deposit ini merupakan simulasi akademik.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Pertahankan'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ya, batalkan'),
          ),
        ],
      ),
    );
    if (setuju != true || !mounted || sedangBatal) return;
    setState(() {
      sedangBatal = true;
      pesan = null;
    });
    String hasil;
    try {
      await widget.api.batalkanReservasi(widget.id);
      hasil = 'Reservasi dibatalkan dan slot dilepas.';
    } on PostgrestException catch (error) {
      hasil = error.code == 'P0001'
          ? error.message
          : 'Konfirmasi pembatalan belum diterima. Periksa status terbaru.';
    } catch (_) {
      hasil = 'Konfirmasi pembatalan belum diterima. Periksa status terbaru.';
    }
    if (!mounted) return;
    setState(() {
      pesan = hasil;
      rincian = loadDetail();
      sedangBatal = false;
    });
  }

  Widget isi(RincianReservasi detail) {
    final data = detail.reservasi;
    final sekarang = DateTime.now();
    final tema = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          color: data.status == 'no_show'
              ? latarTidakHadir
              : data.mendatang(sekarang)
              ? tema.colorScheme.primaryContainer
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                data.labelStatus(sekarang),
                style: tema.textTheme.titleMedium?.copyWith(
                  color: switch (data.status) {
                    'cancelled' => tema.colorScheme.error,
                    'no_show' => warnaTidakHadir,
                    _ => tema.colorScheme.primary,
                  },
                ),
              ),
              const SizedBox(height: 12),
              const Text('Kode booking'),
              SelectableText(data.kode, style: tema.textTheme.titleLarge),
              const SizedBox(height: 12),
              Text(data.dokter, style: tema.textTheme.titleMedium),
              Text(data.jadwal),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Text('Layanan dan add-on', style: tema.textTheme.titleLarge),
        const SizedBox(height: 10),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (detail.items.isEmpty)
                const Text('Rincian layanan belum tersedia.'),
              for (final (indeks, item) in detail.items.indexed) ...[
                if (indeks > 0) const Divider(height: 24),
                Text(
                  item['service_name'] as String,
                  style: tema.textTheme.titleMedium,
                ),
                Text(
                  '${item['duration_minutes']} menit · ${formattingHarga(item['unit_price'] as int)}',
                ),
                for (final addon in item['reservation_item_addons'] as List)
                  Text(
                    '${addon['addon_name']} · ${formattingHarga(addon['price'] as int)}',
                  ),
                const SizedBox(height: 4),
                Text('Subtotal ${formattingHarga(item['line_total'] as int)}'),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Total ${formattingHarga(data.total)}',
                style: tema.textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              if (detail.metode != null)
                Text('Metode simulasi · ${detail.metode}'),
              Text('Deposit simulasi · ${formattingHarga(data.deposit)}'),
              Text('Estimasi sisa bayar · ${formattingHarga(data.sisaBayar)}'),
            ],
          ),
        ),
        if (data.alasan != null)
          Text('Alasan pembatalan klinik · ${data.alasan}'),
        if (data.mendatang(sekarang)) Text(data.slot.aturanBatal),
        if (data.mendatang(sekarang) && !data.dapatBatal(sekarang))
          TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const BantuanPage()),
            ),
            child: const Text('Bantuan klinik'),
          ),
        if (sedangBatal) ...[
          const SizedBox(height: 16),
          const LinearProgressIndicator(),
        ] else if (data.dapatBatal(sekarang)) ...[
          const SizedBox(height: 20),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: tema.colorScheme.error,
            ),
            onPressed: () => konfirmasiPembatalan(data),
            child: const Text('Batalkan reservasi'),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !sedangBatal,
      child: Scaffold(
        appBar: AppBar(title: const Text('Detail reservasi')),
        body: SafeArea(
          child: FutureBuilder<RincianReservasi?>(
            future: rincian,
            builder: (context, snapshot) {
              final detail = snapshot.data;
              return DaftarHalaman(
                children: [
                  if (pesan != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(pesan!),
                    ),
                  if (snapshot.connectionState == ConnectionState.waiting)
                    const LinearProgressIndicator()
                  else if (snapshot.hasError || detail == null) ...[
                    Text(
                      snapshot.hasError
                          ? 'Detail gagal dimuat. Periksa koneksi lalu coba lagi.'
                          : 'Reservasi ini tidak tersedia.',
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        rincian = loadDetail();
                      }),
                      child: const Text('Coba lagi'),
                    ),
                  ] else
                    isi(detail),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
