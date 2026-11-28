import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:uts_moprog/main.dart';

import 'widget_test.dart'
    show clientUji, jsonResponse, pasienA, sesi, ketukTerlihat;

void main() {
  testWidgets(
    'Pengingat mengikuti preferensi dan pembatalan memperbarui riwayat',
    (tester) async {
      final sekarang = DateTime.now().toUtc();
      final lama = {
        'id': 'reservasi-lama',
        'booking_code': 'DENT-LAMA',
        'doctor_name': 'drg. Demo',
        'start_at': sekarang
            .subtract(const Duration(days: 2))
            .toIso8601String(),
        'end_at': sekarang
            .subtract(const Duration(days: 2, minutes: -45))
            .toIso8601String(),
        'status': 'confirmed',
        'total_price': 450000,
        'deposit_amount': 135000,
        'remaining_amount': 315000,
      };
      final baru = {
        ...lama,
        'id': 'reservasi-baru',
        'schedule_version': 2,
        'patient_reschedule_used': true,
        'booking_code': 'DENT-BARU',
        'start_at': sekarang.add(const Duration(days: 1)).toIso8601String(),
        'end_at': sekarang
            .add(const Duration(days: 1, minutes: 45))
            .toIso8601String(),
      };
      final profil = <String, dynamic>{
        'full_name': 'Pasien A',
        'phone': '',
        'show_appointment_reminder': true,
      };
      int pembatalan = 0;
      final client = await clientUji(
        tester,
        MockClient((request) async {
          final filter = request.url.queryParameters;
          switch (request.url.path) {
            case '/rest/v1/rpc/is_clinic_admin':
              return jsonResponse(request, false);
            case '/auth/v1/token':
              return jsonResponse(request, sesi(pasienA));
            case '/rest/v1/profiles':
              expect(filter['id'], 'eq.pasien-a');
              if (request.method == 'PATCH') {
                profil.addAll(jsonDecode(request.body) as Map<String, dynamic>);
              }
              if (filter['select'] == 'show_appointment_reminder') {
                return jsonResponse(request, {
                  'show_appointment_reminder':
                      profil['show_appointment_reminder'],
                });
              }
              return jsonResponse(request, [profil]);
            case '/rest/v1/services':
            case '/rest/v1/cart_items':
              return jsonResponse(request, []);
            case '/rest/v1/reservations':
              expect(filter['user_id'], 'eq.pasien-a');
              if (filter['limit'] == '1') {
                expect(filter['status'], 'eq.confirmed');
                expect(filter['start_at'], startsWith('gt.'));
                expect(filter['order'], startsWith('start_at.asc'));
                return jsonResponse(request, [
                  if (baru['status'] == 'confirmed') baru,
                ]);
              }
              if (filter['id'] != null) {
                final reservasi = filter['id'] == 'eq.reservasi-baru'
                    ? baru
                    : lama;
                return jsonResponse(request, [
                  {
                    ...reservasi,
                    'reservation_items': [
                      {
                        'service_name': 'Scaling snapshot',
                        'unit_price': 350000,
                        'duration_minutes': 45,
                        'line_total': 450000,
                        'reservation_item_addons': [
                          {'addon_name': 'Anestesi lokal', 'price': 100000},
                        ],
                      },
                    ],
                    'payments': {'method': 'QRIS'},
                  },
                ]);
              }
              return jsonResponse(request, [lama, baru]);
            case '/rest/v1/rpc/cancel_visit_version':
              expect(jsonDecode(request.body), {
                'p_id': 'reservasi-baru',
                'p_version': 2,
              });
              pembatalan++;
              baru['status'] = 'cancelled';
              return http.Response('', 204, request: request);
            default:
              throw StateError(request.url.path);
          }
        }),
      );
      await client.auth.signInWithPassword(
        email: pasienA['email']!,
        password: 'demo',
      );
      await tester.pumpWidget(Myapp(supabase: client));
      await tester.pumpAndSettle();

      Future<void> tap(Finder finder) => ketukTerlihat(tester, finder);

      expect(find.text('Kunjungan berikutnya'), findsOneWidget);
      await tap(find.text('Akun'));
      await tap(find.byType(Switch));
      await tester.pumpAndSettle(const Duration(seconds: 5));
      await tap(find.text('Beranda'));
      expect(profil['show_appointment_reminder'], false);
      expect(find.text('Kunjungan berikutnya'), findsNothing);

      await tap(find.text('Reservasi'));
      expect(find.text('Mendatang'), findsOneWidget);
      expect(find.text('Riwayat'), findsOneWidget);
      await tap(find.textContaining('DENT-LAMA'));
      expect(find.text('Jadwal telah berlalu'), findsOneWidget);
      expect(find.text('Batalkan reservasi'), findsNothing);
      await tap(find.byType(BackButton));
      await tap(find.textContaining('DENT-BARU'));
      expect(find.text('Scaling snapshot'), findsOneWidget);
      expect(find.text('Ubah jadwal'), findsNothing);
      expect(
        find.text('Jatah ubah jadwal mandiri sudah digunakan.'),
        findsOneWidget,
      );
      expect(find.text('Hubungi klinik via WhatsApp'), findsOneWidget);
      expect(find.textContaining('Anestesi lokal'), findsOneWidget);
      expect(find.textContaining('Rp 135.000'), findsOneWidget);
      expect(find.textContaining('Rp 315.000'), findsOneWidget);
      await tap(find.text('Batalkan reservasi'));
      await tap(find.text('Pertahankan'));
      expect(pembatalan, 0);
      await tap(find.text('Batalkan reservasi'));
      await tap(find.text('Ya, batalkan'));
      expect(pembatalan, 1);
      expect(find.text('Dibatalkan'), findsOneWidget);
      expect(find.text('Batalkan reservasi'), findsNothing);

      await tap(find.byType(BackButton));
      expect(find.text('Belum ada reservasi mendatang.'), findsOneWidget);
      final teksBatal = find.textContaining('DENT-BARU · Dibatalkan');
      expect(teksBatal, findsOneWidget);
      final kartu = find.ancestor(of: teksBatal, matching: find.byType(Card));
      expect(tester.widget<Card>(kartu).color, isNotNull);
      final kartuLama = find.ancestor(
        of: find.textContaining('DENT-LAMA · Jadwal telah berlalu'),
        matching: find.byType(Card),
      );
      expect(tester.widget<Card>(kartuLama).color, isNull);
      lama['status'] = 'completed';
      await tap(find.byTooltip('Muat ulang reservasi'));
      final selesai = find.ancestor(
        of: find.textContaining('DENT-LAMA · Selesai'),
        matching: find.byType(Card),
      );
      expect(
        tester.widget<Card>(selesai).color,
        Theme.of(tester.element(selesai)).colorScheme.primaryContainer,
      );
      lama['status'] = 'no_show';
      await tap(find.byTooltip('Muat ulang reservasi'));
      await tap(find.textContaining('DENT-LAMA · Tidak hadir'));
      expect(find.text('Tidak hadir'), findsOneWidget);
      expect(find.text('Batalkan reservasi'), findsNothing);
      await tap(find.byType(BackButton));
      await tap(find.text('Akun'));
      await tap(find.byType(Switch));
      await tester.pumpAndSettle(const Duration(seconds: 5));
      await tap(find.text('Bantuan'));
      expect(find.text('Kontak klinik'), findsOneWidget);
      expect(find.text('Hubungi via WhatsApp'), findsOneWidget);
      await tap(find.byType(BackButton));
      await tap(find.text('Beranda'));
      expect(profil['show_appointment_reminder'], true);
      expect(find.text('Kunjungan berikutnya'), findsNothing);
    },
  );
}
