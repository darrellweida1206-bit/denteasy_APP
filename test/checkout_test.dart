import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:uts_moprog/checkout.dart';
import 'package:uts_moprog/main.dart';

import 'widget_test.dart'
    show clientUji, jsonResponse, pasienA, sesi, ketukTerlihat;

void main() {
  for (final dariKeranjang in [false, true]) {
    testWidgets(
      'Checkout ${dariKeranjang ? "keranjang" : "langsung"} dari akun sampai pembatalan',
      (tester) async {
        if (!dariKeranjang) {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = const Size(360, 780);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
        }
        const scaling = {
          'id': 3,
          'name': 'Scaling',
          'description': 'Layanan demo',
          'image_path': 'assets/scalling.png',
          'price': 350000,
          'duration_minutes': 45,
        };
        const tambal = {
          'id': 4,
          'name': 'Tambal Gigi',
          'description': 'Layanan demo',
          'image_path': 'assets/tambal.png',
          'price': 450000,
          'duration_minutes': 60,
        };
        const addon = {'id': 9, 'name': 'Anestesi lokal', 'price': 100000};
        final anak = {...tambal, 'id': 5, 'name': 'Perawatan Anak'};
        final keranjang = <int, List<int>>{if (dariKeranjang) 5: []};
        final sekarang = waktuWib(DateTime.now());
        final menit = dariKeranjang ? 105 : 45;
        final total = dariKeranjang ? 900000 : 450000;
        var hari = DateTime(sekarang.year, sekarang.month, sekarang.day + 1);
        if (hari.weekday == DateTime.sunday) {
          hari = DateTime(hari.year, hari.month, hari.day + 1);
        }
        final mulai = DateTime.utc(hari.year, hari.month, hari.day, 2);
        Map<String, String> rentang(DateTime jam) => {
          'start_at': jam.toIso8601String(),
          'end_at': jam.add(Duration(minutes: menit)).toIso8601String(),
        };

        final jadwal = rentang(mulai);
        final requests = <Map<String, dynamic>>[];
        Map<String, dynamic>? reservasi;
        final client = await clientUji(
          tester,
          MockClient((request) async {
            switch (request.url.path) {
              case '/auth/v1/signup':
                return jsonResponse(request, pasienA);
              case '/rest/v1/rpc/is_clinic_admin':
                return jsonResponse(request, false);
              case '/auth/v1/token':
                return jsonResponse(request, sesi(pasienA));
              case '/rest/v1/services':
                return jsonResponse(request, [scaling, tambal]);
              case '/rest/v1/addons':
                return jsonResponse(request, [addon]);
              case '/rest/v1/rpc/save_cart_item':
                final body = jsonDecode(request.body) as Map<String, dynamic>;
                final id = body['p_service_id'] as int;
                keranjang[id] = List<int>.from(body['p_addon_ids'] as List);
                return jsonResponse(request, id + 24);
              case '/rest/v1/cart_items':
                final filter = request.url.queryParameters['service_id'];
                return jsonResponse(request, [
                  for (final item in keranjang.entries)
                    if (filter == null || filter == 'eq.${item.key}')
                      {
                        'id': item.key + 24,
                        'service_id': item.key,
                        'services': {3: scaling, 4: tambal, 5: anak}[item.key],
                        'cart_item_addons': [
                          if (item.value.contains(9)) {'addons': addon},
                        ],
                      },
                ]);
              case '/rest/v1/reservations':
                final detail = request.url.queryParameters.containsKey('id');
                return jsonResponse(request, [
                  if (reservasi != null)
                    {
                      ...reservasi!,
                      if (detail)
                        'reservation_items': [
                          for (final layanan in [
                            scaling,
                            if (dariKeranjang) tambal,
                          ])
                            {
                              'service_name': layanan['name'],
                              'duration_minutes': layanan['duration_minutes'],
                              'unit_price': layanan['price'],
                              'line_total': 450000,
                              'reservation_item_addons': [
                                if (layanan == scaling)
                                  {
                                    'addon_name': addon['name'],
                                    'price': addon['price'],
                                  },
                              ],
                            },
                        ],
                      if (detail) 'payments': {'method': 'QRIS'},
                    },
                ]);
              case '/rest/v1/rpc/cancel_reservation':
                expect(
                  jsonDecode(request.body)['p_reservation_id'],
                  reservasi!['id'],
                );
                reservasi!['status'] = 'cancelled';
                return http.Response('', 204, request: request);
              case '/rest/v1/rpc/available_doctors':
                return jsonResponse(request, [
                  {'id': 7, 'name': 'drg. Demo'},
                ]);
              case '/rest/v1/rpc/get_schedule_slots':
              case '/rest/v1/rpc/get_available_slots':
                expect(jsonDecode(request.body), {
                  'p_doctor_id': 7,
                  'p_date': tanggalApi(hari),
                  'p_duration_minutes': menit,
                });
                if (request.url.path.endsWith('/get_available_slots')) {
                  expect(dariKeranjang, false);
                  return jsonResponse(request, [jadwal]);
                }
                if (!dariKeranjang) {
                  return jsonResponse(request, {'code': 'PGRST202'}, 404);
                }
                return jsonResponse(request, [
                  {
                    ...rentang(mulai.subtract(const Duration(minutes: 15))),
                    'status': 'past',
                  },
                  {...jadwal, 'status': 'available'},
                  {
                    ...rentang(mulai.add(const Duration(minutes: 15))),
                    'status': 'unavailable',
                  },
                ]);
              case '/rest/v1/profiles':
                return jsonResponse(request, {
                  'full_name': 'Pasien fiktif',
                  'phone': '081234567890',
                  'show_appointment_reminder': false,
                });
              case '/rest/v1/rpc/create_reservation':
                final body = jsonDecode(request.body) as Map<String, dynamic>;
                requests.add(body);
                expect(body['p_from_cart'], dariKeranjang);
                expect(body['p_expected_total'], total);
                expect(body['p_expected_minutes'], menit);
                expect(body['p_method'], 'QRIS');
                expect(body['p_start_at'], jadwal['start_at']);
                expect(body['p_doctor_id'], 7);
                final items =
                    List<Map<String, dynamic>>.from(body['p_items'] as List)
                      ..sort(
                        (a, b) => (a['service_id'] as int).compareTo(
                          b['service_id'] as int,
                        ),
                      );
                expect(items, [
                  {
                    'service_id': 3,
                    'addon_ids': [9],
                    if (dariKeranjang) 'cart_item_id': 27,
                  },
                  if (dariKeranjang)
                    {'service_id': 4, 'addon_ids': [], 'cart_item_id': 28},
                ]);
                if (requests.length == 1) {
                  if (dariKeranjang) {
                    return jsonResponse(request, {
                      'code': 'P0001',
                      'message': 'Jadwal baru saja terisi. Pilih slot lain.',
                    }, 400);
                  }
                  return jsonResponse(request, {
                    'message': 'Respons terputus',
                  }, 504);
                }
                if (dariKeranjang) {
                  for (final item in items) {
                    keranjang.remove(item['service_id']);
                  }
                }
                reservasi = {
                  ...jadwal,
                  'id': 'booking-test',
                  'booking_code': 'DENT-TEST',
                  'doctor_name': 'drg. Demo',
                  'status': 'confirmed',
                  'total_price': total,
                  'deposit_amount': dariKeranjang ? 270000 : 135000,
                  'remaining_amount': dariKeranjang ? 630000 : 315000,
                };
                return jsonResponse(request, reservasi!);
              default:
                throw StateError(request.url.path);
            }
          }),
        );
        await tester.pumpWidget(Myapp(supabase: client));
        Future<void> tap(Finder finder) => ketukTerlihat(tester, finder);

        await tester.pumpAndSettle();
        await tap(find.text('Daftar'));
        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(0), 'Pasien fiktif');
        await tester.enterText(fields.at(1), '081234567890');
        await tester.enterText(fields.at(2), pasienA['email']!);
        await tester.enterText(fields.at(3), 'password-demo');
        await tap(find.text('Daftar'));
        await tester.enterText(fields.at(1), 'password-demo');
        await tap(find.widgetWithText(FilledButton, 'Masuk'));
        await tap(find.text('Tambal Gigi'));
        await tap(find.text('Tambah ke keranjang'));
        await tap(find.byType(BackButton));
        await tap(find.text('Scaling'));
        await tap(find.text('Anestesi lokal'));
        if (dariKeranjang) {
          await tap(find.text('Tambah ke keranjang'));
          await tap(find.byType(BackButton));
          await tap(find.byIcon(Icons.shopping_cart));
          await tap(
            find.byWidgetPredicate(
              (w) => w is Checkbox && w.semanticLabel == 'Pilih Perawatan Anak',
            ),
          );
          expect(find.text('2 layanan dipilih'), findsOneWidget);
          await tap(find.text('Pilih Jadwal'));
        } else {
          await tap(find.text('Reservasi langsung'));
        }
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Lihat ringkasan'),
              )
              .onPressed,
          isNull,
        );
        await tap(find.byType(DropdownButtonFormField<int>));
        await tap(find.text('drg. Demo').last);
        await tap(find.text('Pilih tanggal'));
        final picker = tester.widget<DatePickerDialog>(
          find.byType(DatePickerDialog),
        );
        expect(picker.lastDate.difference(picker.firstDate).inDays, 30);
        expect(picker.selectableDayPredicate, isNull);
        if (picker.initialDate!.month != hari.month) {
          await tap(find.byIcon(Icons.chevron_right).last);
        }
        await tap(find.text('${hari.day}').last);
        final ok = MaterialLocalizations.of(
          tester.element(find.byType(DatePickerDialog)),
        ).okButtonLabel;
        await tap(find.text(ok));
        if (dariKeranjang) {
          final jamLewat = find.widgetWithText(ChoiceChip, '08.45');
          final jamTersedia = find.widgetWithText(ChoiceChip, '09.00');
          final jamTerisi = find.widgetWithText(ChoiceChip, '09.15');
          final barTanggal = find.widgetWithIcon(
            OutlinedButton,
            Icons.calendar_month_outlined,
          );
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          for (final lebar in [480.0, 360.0]) {
            tester.view.physicalSize = Size(lebar, 780);
            await tester.pumpAndSettle();
            final tanggal = tester.getRect(barTanggal);
            final pertama = tester.getRect(jamLewat);
            final tengah = tester.getRect(jamTersedia);
            final terakhir = tester.getRect(jamTerisi);
            expect(pertama.left, closeTo(tanggal.left, 0.01));
            expect(terakhir.right, closeTo(tanggal.right, 0.01));
            expect(pertama.top, tengah.top);
            expect(terakhir.top, tengah.top);
            expect(pertama.width, closeTo(tengah.width, 0.01));
            expect(terakhir.width, closeTo(tengah.width, 0.01));
            expect(pertama.height, tengah.height);
            expect(terakhir.height, tengah.height);
          }
          expect(find.text('Sudah lewat'), findsNothing);
          expect(find.text('Tidak tersedia'), findsNothing);
          expect(
            tester.widget<Text>(find.text('08.45')).semanticsLabel,
            '08.45, Sudah lewat',
          );
          expect(
            tester.widget<Text>(find.text('09.15')).style?.decoration,
            TextDecoration.lineThrough,
          );
          for (final chip in [jamLewat, jamTerisi]) {
            expect(tester.widget<ChoiceChip>(chip).onSelected, isNull);
            await tap(chip);
          }
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Lihat ringkasan'),
                )
                .onPressed,
            isNull,
          );
        }
        Future<void> sampaiPembayaran() async {
          await tap(find.text('09.00'));
          await tap(find.text('Lihat ringkasan'));
          expect(find.text('Pasien fiktif'), findsOneWidget);
          expect(
            find.textContaining(
              dariKeranjang ? '09.00–10.45 WIB' : '09.00–09.45 WIB',
            ),
            findsOneWidget,
          );
          await tap(find.text('Lanjut ke pembayaran'));
          expect(
            tester
                .widget<FilledButton>(
                  find.widgetWithText(
                    FilledButton,
                    'Konfirmasi pembayaran simulasi',
                  ),
                )
                .onPressed,
            isNull,
          );
          await tap(find.text('QRIS'));
          await tap(find.text('Konfirmasi pembayaran simulasi'));
        }

        await sampaiPembayaran();
        if (dariKeranjang) {
          await tap(find.text('Pilih jadwal lain'));
          expect(find.text('Pilih Jadwal'), findsOneWidget);
          await sampaiPembayaran();
        } else {
          await tap(find.text('Coba lagi'));
          expect(requests[0], requests[1]);
        }
        expect(find.text('DENT-TEST'), findsOneWidget);
        expect(
          find.textContaining(dariKeranjang ? 'Rp 270.000' : 'Rp 135.000'),
          findsOneWidget,
        );
        expect(
          find.textContaining(dariKeranjang ? 'Rp 630.000' : 'Rp 315.000'),
          findsOneWidget,
        );
        if (dariKeranjang) {
          await tap(find.text('Kembali ke Beranda'));
        } else {
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        }
        expect(find.text('Daftar Layanan'), findsOneWidget);
        await tap(find.byIcon(Icons.shopping_cart));
        expect(keranjang.keys, [dariKeranjang ? 5 : 4]);
        expect(
          find.text(dariKeranjang ? 'Perawatan Anak' : 'Tambal Gigi'),
          findsOneWidget,
        );
        await tap(find.byIcon(Icons.calendar_month));
        await tap(find.textContaining('DENT-TEST'));
        expect(find.text('Metode simulasi · QRIS'), findsOneWidget);
        await tap(find.text('Batalkan reservasi'));
        await tap(find.text('Ya, batalkan'));
        await tap(find.byType(BackButton));
        expect(find.textContaining('DENT-TEST · Dibatalkan'), findsOneWidget);
        expect(requests.length, 2);
      },
    );
  }
}
