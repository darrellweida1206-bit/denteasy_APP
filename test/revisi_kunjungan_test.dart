import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:uts_moprog/bantuan_page.dart';
import 'package:uts_moprog/model_reservasi.dart';
import 'package:uts_moprog/main.dart';
import 'package:uts_moprog/notifikasi.dart';
import 'package:uts_moprog/perubahan_jadwal.dart';
import 'package:uts_moprog/supabase_service.dart';
import 'package:uts_moprog/usulan_jadwal.dart';

import 'widget_test.dart'
    show KoneksiNotifikasiUji, clientUji, jsonResponse, pasienA, pasienB, sesi;

void main() {
  testWidgets(
    'Event Supabase memunculkan satu kartu atas tanpa menunggu reload',
    (t) async {
      final socket = KoneksiNotifikasiUji();
      final client = await clientUji(
        t,
        MockClient((r) async {
          if (r.url.path == '/auth/v1/token') {
            return jsonResponse(r, sesi(pasienA));
          }
          if (r.url.path.endsWith('/is_clinic_admin')) {
            return jsonResponse(r, false);
          }
          if (r.url.path.endsWith('/profiles')) {
            return jsonResponse(r, {'show_appointment_reminder': false});
          }
          return jsonResponse(r, []);
        }),
        realtime: socket,
      );
      await client.auth.signInWithPassword(
        email: pasienA['email']!,
        password: 'demo',
      );
      await t.pumpWidget(Myapp(supabase: client));
      await t.pumpAndSettle();
      expect(socket.filter.single['filter'], 'user_id=eq.pasien-a');
      final notice = {
        'id': 'evt-cancel',
        'user_id': pasienA['id'],
        'kind': 'cancel',
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'message': 'Dokter berhalangan',
        'reservation_id': 'visit',
      };
      socket.kirimNotifikasi(notice);
      socket.kirimNotifikasi(notice);
      await t.pump();
      await t.pump();
      expect(find.text('Kunjungan dibatalkan'), findsOneWidget);
      expect(t.getTopLeft(find.text('Kunjungan dibatalkan')).dy, lessThan(80));
      await t.tap(find.byTooltip('Tutup notifikasi'));
      await t.pump();
      expect(find.text('Kunjungan dibatalkan'), findsNothing);
      // A mocked socket has no server close handshake. Stop its SDK timer
      // before the Flutter test runner checks for pending periodic work.
      client.realtime.heartbeatTimer?.cancel();
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'Kartu pembatalan di atas layar dapat ditutup dan membuka detail',
    (t) async {
      var opened = false, dismissed = false;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                const Center(child: Text('Isi halaman')),
                BannerKunjungan(
                  jenis: 'cancel',
                  pesan: 'Dokter berhalangan',
                  lihat: () => opened = true,
                  tutup: () => dismissed = true,
                ),
              ],
            ),
          ),
        ),
      );
      expect(t.getTopLeft(find.text('Kunjungan dibatalkan')).dy, lessThan(80));
      await t.tap(find.text('Lihat detail'));
      await t.tap(find.byTooltip('Tutup notifikasi'));
      expect(opened && dismissed, isTrue);
    },
  );
  testWidgets(
    'Lonceng admin membuka detail dan hasil jawaban memperbarui detail terbuka',
    (t) async {
      final socket = KoneksiNotifikasiUji();
      final awal = hariKunjungan(DateTime.now())
          .add(const Duration(days: 2, hours: 2));
      final baru = awal.add(const Duration(hours: 2));
      var versi = 0, baca = false;
      final jadwal = {
        'id': 'visit',
        'booking_code': 'DENT-UJI',
        'doctor_id': 1,
        'doctor_name': 'drg. Demo',
        'user_id': 'pemilik',
        'status': 'confirmed',
        'total_price': 0,
        'deposit_amount': 0,
        'remaining_amount': 0,
        'profiles': {'full_name': 'Pasien uji', 'phone': '08111'},
        'reservation_items': [],
      };
      final event = <String, dynamic>{
        'id': 'pesan1',
        'user_id': pasienA['id'],
        'actor_id': 'pemilik',
        'for_admin': true,
        'kind': 'booking',
        'reservation_id': 'visit',
        'message': 'Reservasi baru pasien',
        'created_at': DateTime.now().toUtc().toIso8601String(),
      };
      var terkirim = false;
      final db = await clientUji(
        t,
        MockClient((r) async {
          final path = r.url.path;
          if (path.endsWith('/token')) return jsonResponse(r, sesi(pasienA));
          if (path.endsWith('/is_clinic_admin')) return jsonResponse(r, true);
          if (path.endsWith('/reservations')) {
            final mulai = versi == 0 ? awal : baru;
            final row = {
              ...jadwal,
              'start_at': mulai.toIso8601String(),
              'end_at': mulai.add(const Duration(hours: 1)).toIso8601String(),
              'schedule_version': versi,
            };
            return jsonResponse(
              r,
              r.url.queryParameters.containsKey('id') ? row : [row],
            );
          }
          if (path.endsWith('/visit_notifications')) {
            final row = {
              ...event,
              'read_at': baca ? event['created_at'] : null,
            };
            return jsonResponse(
              r,
              r.url.queryParameters.containsKey('id')
                  ? row
                  : (terkirim ? [row] : []),
            );
          }
          if (path.endsWith('/read_visit_notice')) {
            baca = true;
            return jsonResponse(r, true);
          }
          if (path.endsWith('/latest_visit_move')) {
            return jsonResponse(r, {
              'old_start': awal.toIso8601String(),
              'old_end': awal.add(const Duration(hours: 1)).toIso8601String(),
              'new_start': baru.toIso8601String(),
              'new_end': baru.add(const Duration(hours: 1)).toIso8601String(),
              'doctor_changed': false,
            });
          }
          if (path.endsWith('/latest_visit_proposal')) {
            return jsonResponse(r, {
              'id': 'usul',
              'start_at': baru.toIso8601String(),
              'end_at': baru.add(const Duration(hours: 1)).toIso8601String(),
              'expires_at': awal.toIso8601String(),
              'status': versi == 0 ? 'pending' : 'accepted',
              'doctor_name': 'drg. Demo',
              'reason': 'Perubahan praktik',
            });
          }
          return jsonResponse(r, []);
        }),
        realtime: socket,
      );
      await db.auth.signInWithPassword(
        email: pasienA['email']!,
        password: 'demo',
      );
      await t.pumpWidget(Myapp(supabase: db));
      await t.pumpAndSettle();
      terkirim = true;
      socket.kirimNotifikasi(event);
      socket.kirimNotifikasi(event);
      await t.pumpAndSettle();
      expect(find.byType(BannerKunjungan), findsOneWidget);
      final bell = find.byTooltip('Notifikasi');
      expect(
        find.descendant(of: bell, matching: find.text('1')),
        findsOneWidget,
      );
      await t.tap(find.text('Lihat detail'));
      await t.pumpAndSettle();
      expect(find.text('Detail kunjungan'), findsOneWidget);
      expect(baca, isTrue);
      expect(find.text('Menunggu persetujuan pasien'), findsOneWidget);
      versi = 1;
      socket.kirimNotifikasi({
        ...event,
        'id': 'hasil',
        'kind': 'move',
        'message': 'Usulan disetujui',
      });
      await t.pumpAndSettle();
      expect(find.text('Perubahan jadwal terakhir'), findsOneWidget);
      expect(find.text('Disetujui'), findsOneWidget);
      await t.tap(find.byTooltip('Tutup notifikasi'));
      await t.pump();
      socket.kirimNotifikasi({
        ...event,
        'id': 'sendiri',
        'actor_id': pasienA['id'],
        'read_at': event['created_at'],
      });
      await t.pumpAndSettle();
      expect(find.byType(BannerKunjungan), findsNothing);
      db.realtime.heartbeatTimer?.cancel();
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('Dua sesi menerima catatan yang sama tanpa pop-up untuk pelaku', (
    t,
  ) async {
    final sockets = [KoneksiNotifikasiUji(), KoneksiNotifikasiUji()];
    final akun = [pasienA, pasienB];
    final apps = <Widget>[];
    final bersihkan = <VoidCallback>[];
    for (final (i, user) in akun.indexed) {
      final db = await clientUji(
        t,
        MockClient((r) async {
          if (r.url.path.endsWith('/token')) return jsonResponse(r, sesi(user));
          if (r.url.path.endsWith('/is_clinic_admin')) {
            return jsonResponse(r, i == 1);
          }
          if (r.url.path.endsWith('/profiles')) {
            return jsonResponse(r, {'show_appointment_reminder': false});
          }
          return jsonResponse(r, []);
        }),
        realtime: sockets[i],
      );
      await db.auth.signInWithPassword(email: user['email']!, password: 'demo');
      apps.add(Expanded(child: Myapp(supabase: db)));
      bersihkan.add(() => db.realtime.heartbeatTimer?.cancel());
    }
    await t.pumpWidget(Row(textDirection: TextDirection.ltr, children: apps));
    await t.pumpAndSettle();
    final now = DateTime.now().toUtc().toIso8601String();
    for (final (i, socket) in sockets.indexed) {
      final row = {
        'id': 'cancel-$i',
        'kind': 'cancel',
        'reservation_id': 'visit',
        'user_id': akun[i]['id'],
        'actor_id': pasienA['id'],
        'message': 'Pembatalan oleh pasien',
        'created_at': now,
        'read_at': i == 0 ? now : null,
      };
      socket.kirimNotifikasi(row);
      socket.kirimNotifikasi(row);
    }
    await t.pumpAndSettle();
    final banner = find.byType(BannerKunjungan);
    expect(banner, findsOneWidget);
    expect(
      t.getCenter(banner).dx,
      greaterThan(t.getSize(find.byType(Row).first).width / 2),
    );
    final bells = find.byTooltip('Notifikasi');
    expect(bells, findsNWidgets(2));
    expect(
      find.descendant(of: bells.last, matching: find.text('1')),
      findsOneWidget,
    );
    for (final stop in bersihkan) {
      stop();
    }
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('Pasien menjawab usulan dari detail jadwal', (t) async {
    final lama = DateTime.now().toUtc().add(const Duration(days: 1));
    final baru = lama.add(const Duration(hours: 2));
    var status = 'pending';
    var dipindahkan = false;
    final row = {
      'id': 'visit',
      'booking_code': 'DENT-DEMO',
      'doctor_name': 'drg. A',
      'start_at': lama.toIso8601String(),
      'end_at': lama.add(const Duration(hours: 1)).toIso8601String(),
      'schedule_version': 0,
      'status': 'confirmed',
      'total_price': 100,
      'deposit_amount': 30,
      'remaining_amount': 70,
    };
    final client = await clientUji(
      t,
      MockClient((r) async {
        if (r.url.path.endsWith('/latest_visit_proposal')) {
          return jsonResponse(r, {
            'id': 'proposal',
            'status': status,
            'doctor_name': 'drg. B',
            'start_at': baru.toIso8601String(),
            'end_at': baru.add(const Duration(hours: 1)).toIso8601String(),
            'expires_at': lama.toIso8601String(),
            'reason': 'Perubahan praktik',
          });
        }
        expect(r.url.path, endsWith('/respond_visit_proposal'));
        expect(jsonDecode(r.body), {
          'p_proposal': 'proposal',
          'p_accept': true,
        });
        status = 'accepted';
        return jsonResponse(r, status);
      }),
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PanelUsulanJadwal(
            db: client,
            reservasi: Reservasi.fromJson(row),
            sesudahJawab: () => dipindahkan = true,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Jadwal yang masih berlaku'), findsOneWidget);
    expect(find.text('Menunggu persetujuan pasien'), findsOneWidget);
    await t.tap(find.text('Setujui jadwal'));
    await t.pumpAndSettle();
    expect(dipindahkan, isTrue);
    expect(find.text('Disetujui'), findsOneWidget);
  });
  testWidgets('Tautan gagal dibuka tetap menyisakan nomor yang bisa disalin', (
    t,
  ) async {
    Uri? target;
    await t.pumpWidget(
      MaterialApp(
        home: BantuanPage(
          terkaitReservasi: true,
          pembuka: (u) async {
            target = u;
            return false;
          },
        ),
      ),
    );
    await t.tap(find.text('Hubungi via WhatsApp'));
    await t.pumpAndSettle();
    expect(target?.host, 'wa.me');
    expect(target?.path, '/6281247951402');
    expect(find.textContaining('Salin nomor'), findsOneWidget);
    expect(
      t.widget<SelectableText>(find.byType(SelectableText)).data,
      '6281247951402',
    );
  });
  testWidgets('Sesi Google pasien baru mengisi telepon sebelum Beranda', (
    t,
  ) async {
    final profil = <String, dynamic>{
      'full_name': 'Pasien Uji',
      'phone': '',
      'show_appointment_reminder': true,
    };
    final client = await clientUji(
      t,
      MockClient((r) async {
        if (r.url.path == '/auth/v1/token') {
          return jsonResponse(r, {
            ...sesi(pasienA),
            'user': {
              ...pasienA,
              'app_metadata': {'provider': 'google'},
            },
          });
        }
        if (r.url.path.endsWith('is_clinic_admin')) {
          return jsonResponse(r, false);
        }
        if (r.url.path.endsWith('/profiles')) {
          if (r.method == 'PATCH') profil.addAll(jsonDecode(r.body));
          return jsonResponse(
            r,
            r.headers['Accept'] == 'application/vnd.pgrst.object+json' ||
                    r.url.queryParameters['select'] == 'full_name,phone' ||
                    r.method == 'PATCH' ||
                    r.url.queryParameters['select'] ==
                        'show_appointment_reminder'
                ? profil
                : [profil],
          );
        }
        return jsonResponse(r, []);
      }),
    );
    await client.auth.signInWithPassword(
      email: pasienA['email']!,
      password: 'demo',
    );
    await t.pumpWidget(Myapp(supabase: client));
    await t.pumpAndSettle();
    expect(find.text('Lengkapi profil pasien'), findsOneWidget);
    await t.enterText(
      find.widgetWithText(TextFormField, 'No. telepon'),
      '081234567890',
    );
    await t.ensureVisible(find.text('Simpan profil'));
    await t.tap(find.text('Simpan profil'));
    await t.pumpAndSettle();
    expect(profil['phone'], '081234567890');
    expect(find.text('Beranda'), findsWidgets);
    await t.pumpWidget(const SizedBox.shrink());
  });
  test('Nomor WhatsApp dan pesan mengikuti asal tombol', () {
    final link = tautanBantuan('+6281247951402', true)!;
    expect(link.host, 'wa.me');
    expect(link.path, '/6281247951402');
    expect(link.queryParameters['text'], contains('mengubah atau membatalkan'));
    expect(tautanBantuan('', false), isNull);
    expect(
      tautanBantuan('6281247951402', false)!.queryParameters['text'],
      contains('bertanya'),
    );
  });
  testWidgets(
    'Bantuan tanpa nomor memberi keterangan dan menonaktifkan tombol',
    (t) async {
      await t.pumpWidget(const MaterialApp(home: BantuanPage(nomor: '')));
      expect(
        find.text('Nomor WhatsApp klinik belum dikonfigurasi.'),
        findsOneWidget,
      );
      expect(
        t.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
    },
  );
  testWidgets(
    'Satu perubahan menghasilkan satu banner, tetap di kotak masuk, dapat dibaca',
    (t) async {
      final rows = <Map<String, dynamic>>[];
      final client = await clientUji(
        t,
        MockClient((r) async {
          if (r.url.path == '/auth/v1/token') {
            return jsonResponse(r, sesi(pasienA));
          }
          if (r.url.path.endsWith('/read_visit_notice')) {
            expect(jsonDecode(r.body)['p_id'], 'event1');
            rows.first['read_at'] = DateTime.now().toUtc().toIso8601String();
            return http.Response('', 204, request: r);
          }
          expect(r.url.queryParameters['user_id'], 'eq.pasien-a');
          return jsonResponse(r, rows);
        }),
      );
      await client.auth.signInWithPassword(
        email: pasienA['email']!,
        password: 'demo',
      );
      final banner = <String>[];
      final kotak = KotakPasien(
        SupabaseService(client, pasienA['id']!),
        (r) => banner.add(r['id']),
        (_) {},
      );
      await kotak.muat();
      rows.add({
        'id': 'event1',
        'user_id': pasienA['id'],
        'kind': 'proposal',
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'read_at': null,
        'message': 'Jadwal berubah',
        'reservation_id': 'visit1',
      });
      kotak.terimaRealtime({
        ...rows.single,
        'id': 'bukan-pasien',
        'user_id': 'akun-lain',
      });
      kotak.terimaRealtime(rows.single);
      kotak.terimaRealtime(rows.single);
      expect(banner, ['event1']); // Websocket arrives before another HTTP read.
      await kotak.muat(lengkap: false);
      await kotak.muat();
      expect(kotak.belumDibaca, 1);
      expect(banner, ['event1']);
      await kotak.baca('event1');
      expect(kotak.belumDibaca, 0);
      expect(kotak.daftar.length, 1);
      expect(banner, ['event1']);
      kotak.dispose();
    },
  );
  testWidgets(
    'Pindah jadwal menampilkan kedua jadwal dan mengulang dengan ID sama saat respons hilang',
    (t) async {
      final old = hariKunjungan(DateTime.now())
          .add(const Duration(days: 2, hours: 2));
      final baru = old.add(const Duration(hours: 2));
      final requests = <String>[];
      final client = await clientUji(
        t,
        MockClient((r) async {
          if (r.url.path.endsWith('/visit_change_day')) {
            expect(
              jsonDecode(r.body)['p_date'],
              tanggalApi(hariKunjungan(old)),
            );
            return jsonResponse(r, {
              'doctors': [
                {'id': 4, 'name': 'drg. B'},
              ],
              'slots': [
                {
                  'doctor_id': 4,
                  'start_at': old.toIso8601String(),
                  'end_at': old.add(const Duration(hours: 1)).toIso8601String(),
                  'status': 'current',
                },
                {
                  'doctor_id': 4,
                  'start_at': old
                      .add(const Duration(hours: 1))
                      .toIso8601String(),
                  'end_at': baru.toIso8601String(),
                  'status': 'unavailable',
                },
                {
                  'doctor_id': 4,
                  'start_at': baru.toIso8601String(),
                  'end_at': baru
                      .add(const Duration(hours: 1))
                      .toIso8601String(),
                  'status': 'available',
                },
              ],
            });
          }
          expect(r.url.path, endsWith('/move_visit'));
          final body = jsonDecode(r.body);
          expect(body['p_id'], 'visit');
          expect(body['p_version'], 2);
          requests.add(body['p_request']);
          if (requests.length == 1) throw http.ClientException('offline');
          return jsonResponse(r, 'visit');
        }),
      );
      final visit = Reservasi.fromJson({
        'id': 'visit',
        'booking_code': 'DENT-DEMO',
        'doctor_name': 'drg. A',
        'start_at': old.toIso8601String(),
        'end_at': old.add(const Duration(hours: 1)).toIso8601String(),
        'schedule_version': 2,
        'status': 'confirmed',
        'total_price': 100,
        'deposit_amount': 30,
        'remaining_amount': 70,
      });
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) => TextButton(
              onPressed: () => Navigator.push(
                c,
                MaterialPageRoute(
                  builder: (_) => PilihPengganti(
                    db: client,
                    kunjungan: visit,
                    items: const [
                      {'service_name': 'Tambal'},
                    ],
                  ),
                ),
              ),
              child: const Text('Detail'),
            ),
          ),
        ),
      );
      await t.tap(find.text('Detail'));
      await t.pumpAndSettle();
      expect(find.textContaining('Jadwal saat ini'), findsOneWidget);
      expect(
        t
            .widget<ChoiceChip>(
              find.widgetWithText(
                ChoiceChip,
                jamWib(old.add(const Duration(hours: 1))),
              ),
            )
            .onSelected,
        isNull,
      );
      for (var i = 0; i < 2; i++) {
        await t.tap(find.widgetWithText(ChoiceChip, jamWib(baru)));
        await t.pumpAndSettle();
        await t.tap(find.text('Tinjau pilihan'));
        await t.pumpAndSettle();
        expect(find.textContaining('Sebelumnya'), findsOneWidget);
        await t.tap(find.widgetWithText(FilledButton, 'Ubah jadwal'));
        await t.pumpAndSettle();
      }
      expect(requests.length, 2);
      expect(requests.first, requests.last);
      expect(find.text('Detail'), findsOneWidget);
    },
  );
}
