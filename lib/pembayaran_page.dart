// REFERENSI
// UTS Moprog, file pembayaran_page.dart, pilihan metode bayar, rincian deposit 30 persen, dan halaman konfirmasi.
// https://github.com/FerdinandJustin/UTS-Moprog

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'denteasy_ui.dart';
import 'model_reservasi.dart';
import 'supabase_service.dart';

// Halaman pembayaran simulasi. Pasien memilih metode lalu mengonfirmasi deposit 30 persen.
class PembayaranPage extends StatefulWidget {
  const PembayaranPage({
    super.key,
    required this.pesanan,
    required this.api,
    required this.onBerhasil,
  });
  final Checkout pesanan;
  final SupabaseService api;
  final VoidCallback onBerhasil;
  @override
  State<PembayaranPage> createState() => _PembayaranPageState();
}

class _PembayaranPageState extends State<PembayaranPage> {
  // Satu ID per checkout, termasuk saat pengguna mengulang setelah koneksi putus.
  final requestId = requestIdBaru();
  String? metode;
  String? pesan;
  bool memproses = false;
  bool menungguKepastian = false;
  PerbaikanCheckout? perbaikan;

  // Mengirim reservasi ke database. Jika berhasil pindah ke halaman konfirmasi. Jika ditolak karena
  // jadwal atau layanan berubah, pasien diminta memperbaiki pilihan.
  Future<void> konfirmasi() async {
    final pilihan = metode;
    if (pilihan == null || memproses || perbaikan != null) return;
    setState(() {
      memproses = true;
      pesan = null;
    });
    try {
      final bukti = await widget.api.buatReservasi(
        widget.pesanan,
        pilihan,
        requestId,
      );
      if (!mounted) return;
      widget.onBerhasil();
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) => KonfirmasiPage(bukti: bukti, metode: pilihan),
        ),
        (route) => route.isFirst,
      );
    } on PostgrestException catch (error) {
      if (!mounted) return;
      if (error.code == 'P0001') {
        final teks = error.message.toLowerCase();
        final masalahJadwal =
            teks.contains('jadwal') ||
            teks.contains('slot') ||
            teks.contains('jam kunjungan') ||
            teks.contains('dokter');
        perbaikan = masalahJadwal
            ? PerbaikanCheckout.jadwal
            : PerbaikanCheckout.layanan;
        setState(() {
          menungguKepastian = false;
          pesan = error.message;
        });
      } else {
        responsBelumPasti();
      }
    } catch (_) {
      if (mounted) responsBelumPasti();
    } finally {
      if (mounted) setState(() => memproses = false);
    }
  }

  // Dipakai saat koneksi putus dan hasilnya belum diketahui. Pasien boleh mencoba lagi dengan kode
  // transaksi yang sama.
  void responsBelumPasti() {
    setState(() {
      menungguKepastian = true;
      pesan = 'Konfirmasi belum diterima. Periksa koneksi dan coba lagi untuk memeriksa transaksi yang sama.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final pesanan = widget.pesanan;
    final tema = Theme.of(context);
    return PopScope(
      canPop: !memproses,
      child: Scaffold(
        appBar: AppBar(title: const Text('Pembayaran simulasi')),
        body: SafeArea(
          bottom: false,
          child: DaftarHalaman(
            children: [
              Panel(
                color: tema.colorScheme.primaryContainer,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Deposit simulasi · 30%',
                      style: tema.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      formattingHarga(pesanan.deposit),
                      style: tema.textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 10),
                    Text('Total layanan · ${formattingHarga(pesanan.total)}'),
                    Text(
                      'Estimasi sisa bayar · ${formattingHarga(pesanan.total - pesanan.deposit)}',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const PesanPanel(
                'Pembayaran ini hanya simulasi akademik. Tidak ada uang yang ditransfer.',
                ikon: Icons.info_outline,
              ),
              const SizedBox(height: 24),
              Text('Pilih metode simulasi', style: tema.textTheme.titleLarge),
              const SizedBox(height: 10),
              // Pilihan metode simulasi BCA, GoPay, atau QRIS.
              RadioGroup<String>(
                groupValue: metode,
                onChanged: (nilai) => setState(() => metode = nilai),
                child: Column(
                  children: [
                    for (final pilihan in ['BCA', 'GoPay', 'QRIS'])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Card(
                          color: pilihan == metode
                              ? tema.colorScheme.primaryContainer
                              : null,
                          clipBehavior: Clip.antiAlias,
                          child: RadioListTile<String>(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                            ),
                            secondary: Icon(switch (pilihan) {
                              'BCA' => Icons.account_balance_outlined,
                              'GoPay' => Icons.account_balance_wallet_outlined,
                              _ => Icons.qr_code_2,
                            }, color: tema.colorScheme.onSurfaceVariant),
                            title: Text(pilihan),
                            value: pilihan,
                            enabled:
                                !memproses &&
                                !menungguKepastian &&
                                perbaikan == null,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: AreaTindakan(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(pesanan.slot.aturanBatal),
              const SizedBox(height: 8),
              if (memproses) ...[
                const LinearProgressIndicator(),
                const SizedBox(height: 8),
              ],
              if (pesan != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    pesan!,
                    style: TextStyle(color: tema.colorScheme.error),
                  ),
                ),
              if (perbaikan != null)
                FilledButton(
                  onPressed: () => Navigator.pop(context, perbaikan),
                  child: Text(
                    perbaikan == PerbaikanCheckout.jadwal
                        ? 'Pilih jadwal lain'
                        : 'Muat ulang layanan',
                  ),
                )
              else
                FilledButton(
                  onPressed: metode == null || memproses ? null : konfirmasi,
                  child: Text(
                    memproses
                        ? 'Memproses…'
                        : menungguKepastian
                        ? 'Coba lagi'
                        : 'Konfirmasi pembayaran simulasi',
                    textAlign: TextAlign.center,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// Halaman bukti reservasi berisi kode booking, jadwal, dan rincian deposit.
class KonfirmasiPage extends StatelessWidget {
  const KonfirmasiPage({super.key, required this.bukti, required this.metode});
  final Map<String, dynamic> bukti;
  final String metode;

  @override
  Widget build(BuildContext context) {
    final slot = Slot.fromJson(bukti);
    final terkonfirmasi = bukti['status'] == 'confirmed';
    final tema = Theme.of(context);
    final warnaStatus = terkonfirmasi
        ? const Color(0xFF12624F)
        : tema.colorScheme.error;

    return Scaffold(
      appBar: AppBar(title: const Text('Konfirmasi reservasi')),
      body: SafeArea(
        bottom: false,
        child: DaftarHalaman(
          children: [
            Panel(
              color: terkonfirmasi
                  ? const Color(0xFFE5F5EF)
                  : tema.colorScheme.errorContainer,
              child: Column(
                children: [
                  const SizedBox(height: 8),
                  Icon(
                    terkonfirmasi
                        ? Icons.check_circle_outline
                        : Icons.event_busy_outlined,
                    color: warnaStatus,
                    size: 44,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    terkonfirmasi
                        ? 'Reservasi terkonfirmasi'
                        : 'Reservasi dibatalkan',
                    style: tema.textTheme.headlineSmall?.copyWith(
                      color: warnaStatus,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  const Text('Kode booking'),
                  SelectableText(
                    bukti['booking_code'] as String,
                    style: tema.textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    bukti['doctor_name'] as String,
                    style: tema.textTheme.titleMedium,
                  ),
                  Text(
                    '${tanggalKlinik(waktuWib(slot.mulai))} · ${slot.rentang}',
                  ),
                  const Divider(height: 24),
                  Text(
                    'Total layanan · ${formattingHarga(bukti['total_price'] as int)}',
                  ),
                  Text(
                    'Deposit simulasi ($metode) · ${formattingHarga(bukti['deposit_amount'] as int)}',
                  ),
                  Text(
                    'Estimasi sisa bayar · ${formattingHarga(bukti['remaining_amount'] as int)}',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: AreaTindakan(
        child: SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () =>
                Navigator.popUntil(context, (route) => route.isFirst),
            child: const Text('Kembali ke Beranda'),
          ),
        ),
      ),
    );
  }
}
