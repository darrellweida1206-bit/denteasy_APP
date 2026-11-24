part of 'admin_page.dart';

Future<void> bukaRiwayatPasien(
  BuildContext context,
  SupabaseClient db,
  Map<String, dynamic> reservasi,
) => Navigator.push<void>(
  context,
  MaterialPageRoute(
    builder: (_) => _RiwayatPasienAdmin(
      db: db,
      pasienId: reservasi['user_id'] as String,
      nama: reservasi['profiles']?['full_name'] ?? 'Pasien',
      telepon: reservasi['profiles']?['phone'] ?? '',
    ),
  ),
);

class _RiwayatPasienAdmin extends StatefulWidget {
  const _RiwayatPasienAdmin({
    required this.db,
    required this.pasienId,
    required this.nama,
    required this.telepon,
  });
  final SupabaseClient db;
  final String pasienId;
  final String nama;
  final String telepon;
  @override
  State<_RiwayatPasienAdmin> createState() => _RiwayatPasienAdminState();
}

class _RiwayatPasienAdminState extends State<_RiwayatPasienAdmin> {
  late Future<List<Map<String, dynamic>>> data = muat();
  Future<List<Map<String, dynamic>>> muat() =>
      muatKunjunganAdmin(widget.db, pasienId: widget.pasienId);
  void refresh() => setState(() => data = muat());

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Riwayat pasien'),
      actions: [
        IconButton(
          onPressed: refresh,
          tooltip: 'Muat ulang',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: FutureBuilder(
        future: data,
        builder: (context, s) {
          if (s.hasError) {
            return Center(
              child: TextButton(
                onPressed: refresh,
                child: const Text('Riwayat gagal dimuat. Coba lagi'),
              ),
            );
          }
          if (s.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final kelompok = kelompokKunjungan(
            s.data!,
            (r) => DateTime.parse(r['start_at']),
            hariTerbaruDulu: true,
          );
          return DaftarHalaman(
            children: [
              Text(widget.nama, style: Theme.of(context).textTheme.titleLarge),
              if (widget.telepon.isNotEmpty) Text(widget.telepon),
              if (kelompok.isEmpty)
                const PesanPanel('Belum ada reservasi.', ikon: Icons.history),
              for (final hari in kelompok.entries) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
                  child: Text(
                    MaterialLocalizations.of(context).formatFullDate(hari.key),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                for (final r in hari.value)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      title: Text(
                        (r['reservation_items'] as List)
                            .map((i) => i['service_name'])
                            .join(', '),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${Slot.fromJson(r).rentang}\n${r['doctor_name']} · ${r['booking_code']}',
                          ),
                          LencanaReservasi(r['status']),
                        ],
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => AdminDetail(
                              db: widget.db,
                              id: r['id'],
                              tampilkanRiwayat: false,
                            ),
                          ),
                        );
                        if (mounted) refresh();
                      },
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    ),
  );
}
