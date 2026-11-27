import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:uts_moprog/admin_foto.dart';
import 'package:uts_moprog/admin_master.dart';
import 'package:uts_moprog/admin_page.dart';
import 'package:uts_moprog/admin_reservasi.dart';
import 'package:uts_moprog/admin_agenda.dart';
import 'package:uts_moprog/model_reservasi.dart';

import 'widget_test.dart' show clientUji, jsonResponse, ketukTerlihat;

void main() {
  test('Riwayat mengelompokkan tengah malam WIB dan mengurutkan jam', () {
    final data = [
      '2026-11-24T02:00Z',
      '2026-11-23T16:59Z',
      '2026-11-23T17:00Z',
    ];
    final grup = kelompokKunjungan(data, DateTime.parse, hariTerbaruDulu: true);
    expect(grup.keys.toList(), [
      DateTime.utc(2026, 11, 24),
      DateTime.utc(2026, 11, 23),
    ]);
    expect(grup.values.first, [data[2], data[0]]);
  });

  testWidgets('Agenda, pencarian pasien senama dan perpindahan katalog', (
    tester,
  ) async {
    final awal = hariKunjungan(DateTime.now())
        .subtract(const Duration(hours: 7));
    Map<String, dynamic> reservasi(
      String id,
      int hari,
      String status,
      String pasien,
    ) {
      final mulai = awal.add(Duration(days: hari, hours: 9));
      return {
        'id': id,
        'booking_code': id,
        'doctor_id': 1,
        'doctor_name': 'drg. Demo',
        'user_id': pasien,
        'status': status,
        'start_at': mulai.toIso8601String(),
        'end_at': mulai.add(const Duration(hours: 1)).toIso8601String(),
        'total_price': 0,
        'deposit_amount': 0,
        'remaining_amount': 0,
        'profiles': {
          'full_name': 'Nama Sama',
          'phone': pasien == 'a' ? '08111' : '08222',
        },
        'reservation_items': [
          {'service_name': 'Layanan $id'},
        ],
      };
    }

    final rows = [
      reservasi('A', 0, 'confirmed', 'a'),
      reservasi('B', 6, 'no_show', 'b'),
      reservasi('C', 7, 'confirmed', 'a'),
    ];
    final tunggu = Completer<void>();
    var permintaanAddon = 0;
    final db = await clientUji(
      tester,
      MockClient((req) async {
        switch (req.url.path) {
          case '/rest/v1/rpc/is_clinic_admin':
            return jsonResponse(req, true);
          case '/rest/v1/reservations':
            final q = req.url.queryParametersAll;
            if (q.containsKey('start_at')) {
              expect(q['start_at'], [
                'gte.${awal.toIso8601String()}',
                'lt.${awal.add(const Duration(days: 7)).toIso8601String()}',
              ]);
              return jsonResponse(req, rows.take(2).toList());
            }
            if (q.containsKey('user_id')) {
              expect(q['user_id'], ['eq.b']);
              return jsonResponse(req, [rows[1]]);
            }
            return jsonResponse(req, rows);
          case '/rest/v1/services':
            return jsonResponse(req, [
              {'id': 1, 'name': 'Scaling', 'is_active': true},
            ]);
          case '/rest/v1/addons':
            permintaanAddon++;
            await tunggu.future;
            return jsonResponse(req, [
              {'id': 1, 'name': 'Fluoride', 'is_active': true},
            ]);
          default:
            throw StateError(req.url.path);
        }
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: AdminPage(db: db),
        locale: const Locale('id'),
        supportedLocales: const [Locale('id')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
      ),
    );
    await tester.pumpAndSettle();
    final ringkasan = find.byType(RingkasanStatusAgenda);
    for (final ikon in [
      Icons.event_available_outlined,
      Icons.task_alt,
      Icons.event_busy_outlined,
      Icons.person_off_outlined,
    ]) {
      expect(
        find.descendant(of: ringkasan, matching: find.byIcon(ikon)),
        findsOneWidget,
      );
    }
    int jumlah(String status) =>
        tester
            .widget<RingkasanStatusAgenda>(ringkasan)
            .jumlahPerStatus[status] ??
        0;
    for (final label in labelStatusReservasi.values) {
      expect(
        find.descendant(of: ringkasan, matching: find.text(label)),
        findsOneWidget,
      );
    }
    expect(jumlah('confirmed'), 1);
    expect(jumlah('no_show'), 1);
    expect(jumlah('cancelled'), 0);
    final kalender = MaterialLocalizations.of(
      tester.element(find.byType(AdminPage)),
    );
    final tgl = hariKunjungan(DateTime.parse(rows[1]['start_at']));
    await ketukTerlihat(
      tester,
      find.byTooltip('${kalender.formatFullDate(tgl)}, 1 reservasi'),
    );
    expect(jumlah('confirmed'), 0);
    expect(jumlah('no_show'), 1);
    expect(jumlah('cancelled'), 0);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 750);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpAndSettle();
    final tanggalAgenda = find.descendant(
      of: find.byType(KalenderAgenda),
      matching: find.byType(OutlinedButton),
    );
    final kotakPertama = tester.getRect(tanggalAgenda.first);
    final kotakKedua = tester.getRect(tanggalAgenda.at(1));
    expect(kotakPertama.height, kotakKedua.height);
    expect(kotakKedua.left - kotakPertama.right, greaterThanOrEqualTo(8));
    final gulirAgenda = find.descendant(
      of: find.byType(KalenderAgenda),
      matching: find.byType(SingleChildScrollView),
    );
    await tester.drag(gulirAgenda, const Offset(-220, 0));
    await tester.pumpAndSettle();
    expect(tanggalAgenda.last.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    await tester.pumpAndSettle();
    await ketukTerlihat(tester, find.text('Reservasi'));
    await ketukTerlihat(tester, find.text('Cari pasien'));
    await tester.enterText(find.byType(TextFormField), '08222');
    await tester.pumpAndSettle();
    expect(find.text('Nama Sama'), findsOneWidget);
    await ketukTerlihat(tester, find.text('Nama Sama'));
    expect(find.text('Layanan B'), findsOneWidget);
    expect(
      tester.widget<LencanaReservasi>(find.byType(LencanaReservasi)).status,
      'no_show',
    );
    expect(find.text('Layanan A'), findsNothing);
    await ketukTerlihat(tester, find.byType(BackButton));
    await ketukTerlihat(tester, find.text('Katalog'));
    final atas = find.text('Foto layar awal dan login');
    final tabAddOn = find.widgetWithText(ChoiceChip, 'Add-on');
    expect(
      tester.getBottomLeft(atas).dy,
      lessThan(tester.getTopLeft(tabAddOn).dy),
    );
    await tester.tap(tabAddOn);
    await tester.pump();
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Add-on'))
          .selected,
      true,
    );
    expect(find.text('Scaling'), findsNothing);
    expect(
      tester.getBottomLeft(atas).dy,
      lessThan(tester.getTopLeft(tabAddOn).dy),
    );
    await tester.tap(find.text('Layanan'));
    await tester.pump();
    tunggu.complete();
    await tester.pumpAndSettle();
    expect(find.text('Scaling'), findsOneWidget);
    expect(find.text('Fluoride'), findsNothing);
    await ketukTerlihat(tester, find.text('Add-on'));
    expect(find.text('Fluoride'), findsOneWidget);
    expect(permintaanAddon, 1);
  });

  testWidgets('Tambah layanan meminta gambar dan edit memuat foto tersimpan', (
    tester,
  ) async {
    const layanan = {
      'id': 27,
      'name': 'Layanan uji',
      'description': 'Pemeriksaan',
      'price': 250000,
      'duration_minutes': 45,
      'is_active': true,
      'image_path': 'assets/tambal.png',
    };
    final simpan = <Map<String, dynamic>>[];
    final db = await clientUji(
      tester,
      MockClient((req) async {
        switch (req.url.path) {
          case '/rest/v1/addons':
            return jsonResponse(req, []);
          case '/rest/v1/rpc/admin_save_master':
            simpan.add(jsonDecode(req.body) as Map<String, dynamic>);
            return jsonResponse(req, {});
          default:
            throw StateError(req.url.path);
        }
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Column(
              children: [
                for (final ubah in [false, true])
                  TextButton(
                    onPressed: () => Navigator.push<bool>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => AdminMaster(
                          db: db,
                          jenis: 'services',
                          row: ubah ? layanan : null,
                        ),
                      ),
                    ),
                    child: Text(ubah ? 'Buka edit' : 'Buka tambah'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await ketukTerlihat(tester, find.text('Buka tambah'));
    final foto = find.byType(PemilihFoto);
    expect(tester.widget<PemilihFoto>(foto).foto, isNull);
    expect(find.text('Foto belum dipilih'), findsOneWidget);
    expect(find.text('scalling.png'), findsNothing);
    final isian = find.byType(TextFormField);
    for (final (i, isi) in [
      'Pemeriksaan baru',
      '300000',
      'Perawatan rutin',
      '30',
    ].indexed) {
      await tester.enterText(isian.at(i), isi);
    }
    final tombolSimpan = find.text('Simpan pengaturan');
    await ketukTerlihat(tester, tombolSimpan);
    expect(
      find.text('Pilih gambar layanan sebelum menyimpan.'),
      findsOneWidget,
    );
    expect(find.byType(AlertDialog), findsNothing);
    expect(simpan, isEmpty);
    await ketukTerlihat(tester, find.text('Pilihan gambar lain'));
    await ketukTerlihat(tester, find.byType(DropdownButtonFormField<String>));
    await ketukTerlihat(tester, find.text('Tambal gigi').last);
    expect(tester.widget<PemilihFoto>(foto).foto, 'assets/tambal.png');
    expect(find.text('tambal.png'), findsOneWidget);
    await ketukTerlihat(tester, tombolSimpan);
    await ketukTerlihat(tester, find.widgetWithText(FilledButton, 'Simpan'));
    expect(simpan.single['p_kind'], 'services');
    expect(simpan.single['p_data']['image_path'], 'assets/tambal.png');
    await ketukTerlihat(tester, find.text('Buka edit'));
    expect(tester.widget<PemilihFoto>(foto).fotoTersimpan, 'assets/tambal.png');
    expect(find.text('tambal.png'), findsOneWidget);
  });

  testWidgets('Admin mencatat pasien tidak hadir setelah jadwal berakhir', (
    tester,
  ) async {
    final sekarang = DateTime.now().toUtc();
    var selesai = sekarang.add(const Duration(minutes: 15));
    var status = 'confirmed';
    var tindakan = 0;
    final db = await clientUji(
      tester,
      MockClient((request) async {
        switch (request.url.path) {
          case '/rest/v1/reservations':
            if (request.url.queryParameters['user_id'] == 'eq.pasien-a') {
              return jsonResponse(request, []);
            }
            return jsonResponse(request, {
              'id': 'booking-a',
              'user_id': 'pasien-a',
              'profiles': {
                'full_name': 'Adelia Putri Wicaksono',
                'phone': '081234567890',
              },
              'booking_code': 'DENT-A',
              'start_at': sekarang
                  .subtract(const Duration(minutes: 20))
                  .toIso8601String(),
              'end_at': selesai.toIso8601String(),
              'doctor_name': 'drg. Demo',
              'status': status,
              'total_price': 0,
              'deposit_amount': 0,
              'remaining_amount': 0,
              'reservation_items': [
                {
                  'service_name': 'Perawatan Gigi Anak dan Pemeriksaan Dasar',
                  'line_total': 350000,
                  'reservation_item_addons': [
                    {'addon_name': 'Fluorida', 'price': 50000},
                  ],
                },
              ],
            });
          case '/rest/v1/rpc/admin_reservation':
            expect(jsonDecode(request.body), {
              'p_id': 'booking-a',
              'p_action': 'no_show',
              'p_reason': '',
            });
            status = 'no_show';
            tindakan++;
            return jsonResponse(request, {});
          default:
            throw StateError(request.url.path);
        }
      }),
    );

    Future<void> bukaDetail() async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => AdminDetail(db: db, id: 'booking-a'),
                  ),
                ),
                child: const Text('Buka detail'),
              ),
            ),
          ),
        ),
      );
      await ketukTerlihat(tester, find.text('Buka detail'));
    }

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 750);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await bukaDetail();
    final nama = find.text('Adelia Putri Wicaksono');
    final riwayat = find.widgetWithText(TextButton, 'Lihat riwayat pasien');
    final kotakNama = tester.getRect(nama);
    final kotakRiwayat = tester.getRect(riwayat);
    final layanan = tester.getRect(
      find.text('Perawatan Gigi Anak dan Pemeriksaan Dasar'),
    );
    final harga = tester.getRect(find.text('Rp 350.000'));
    final addOn = tester.getRect(find.text('Fluorida'));
    final hargaAddOn = tester.getRect(find.text('Rp 50.000'));
    expect(layanan.left, kotakNama.left);
    expect(addOn.left, layanan.left);
    expect(harga.left, greaterThan(layanan.right));
    expect(harga.top, closeTo(layanan.top, 1));
    expect(hargaAddOn.right, harga.right);

    expect(kotakRiwayat.left, greaterThan(kotakNama.right));
    expect(kotakRiwayat.center.dy, closeTo(kotakNama.center.dy, 1));
    expect(kotakRiwayat.right, closeTo(340, 1));
    await ketukTerlihat(tester, riwayat);
    expect(find.text('Riwayat pasien'), findsOneWidget);
    await ketukTerlihat(tester, find.byType(BackButton));
    expect(tester.takeException(), isNull);
    expect(find.text('Tandai selesai'), findsNothing);
    expect(find.text('Tandai tidak hadir'), findsNothing);
    await ketukTerlihat(tester, find.byType(BackButton));

    selesai = sekarang.subtract(const Duration(minutes: 1));
    await bukaDetail();
    await tester.scrollUntilVisible(find.text('Tandai tidak hadir'), 120);
    expect(find.text('Tandai selesai'), findsOneWidget);
    expect(find.text('Batalkan reservasi'), findsNothing);
    await ketukTerlihat(tester, find.text('Tandai tidak hadir'));
    expect(find.text('Tandai pasien tidak hadir?'), findsOneWidget);
    await ketukTerlihat(tester, find.text('Kembali'));
    expect(tindakan, 0);
    await ketukTerlihat(tester, find.text('Tandai tidak hadir'));
    await ketukTerlihat(tester, find.text('Konfirmasi'));
    expect(tindakan, 1);
    await bukaDetail();
    expect(
      tester.widget<LencanaReservasi>(find.byType(LencanaReservasi)).status,
      'no_show',
    );
    expect(find.text('Tandai selesai'), findsNothing);
    expect(find.text('Tandai tidak hadir'), findsNothing);
  });
}
