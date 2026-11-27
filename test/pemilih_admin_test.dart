import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:uts_moprog/admin_reservasi.dart';
import 'package:uts_moprog/model_reservasi.dart';
import 'package:uts_moprog/tutup_praktik.dart';

import 'widget_test.dart' show clientUji, jsonResponse, ketukTerlihat;

void main() {
  testWidgets('Admin melihat tanggal yang dikonfirmasi saat jam masih dimuat', (
    t,
  ) async {
    final hari = hariKunjungan(DateTime.now()).add(const Duration(days: 2));
    final awal = hari.add(const Duration(hours: 2));
    final pilihanBaru = awal.add(const Duration(hours: 2));
    final besok = hari.add(const Duration(days: 1));
    final menunggu = Completer<void>();
    final tanggalDiminta = <String>[];
    bool cobaUlang = false;
    final lusa = besok.add(const Duration(days: 1));
    final db = await clientUji(
      t,
      MockClient((r) async {
        if (r.url.path.endsWith('/reservations')) {
          return jsonResponse(r, {
            'id': 'visit',
            'booking_code': 'DENT-UJI',
            'doctor_id': 1,
            'doctor_name': 'drg. Demo',
            'start_at': awal.toIso8601String(),
            'end_at': awal.add(const Duration(hours: 1)).toIso8601String(),
            'status': 'confirmed',
            'schedule_version': 0,
            'total_price': 0,
            'deposit_amount': 0,
            'remaining_amount': 0,
            'reservation_items': [],
            'profiles': {'full_name': 'Pasien uji', 'phone': '08111'},
          });
        }
        if (r.url.path.endsWith('/visit_change_day')) {
          final date = jsonDecode(r.body)['p_date'] as String;
          tanggalDiminta.add(date);
          if (date == tanggalApi(besok)) await menunggu.future;
          if (date == tanggalApi(lusa) && !cobaUlang) {
            return jsonResponse(r, {
              'message': 'offline',
              'code': 'P0001',
            }, 400);
          }
          return jsonResponse(r, {
            'doctors': [
              {'id': 1, 'name': 'drg. Demo'},
            ],
            'slots': [
              if (date == tanggalApi(hari))
                {
                  'doctor_id': 1,
                  'start_at': awal.toIso8601String(),
                  'end_at': awal
                      .add(const Duration(hours: 1))
                      .toIso8601String(),
                  'status': 'current',
                },
              if (date != tanggalApi(besok))
                {
                  'doctor_id': 1,
                  'start_at': pilihanBaru.toIso8601String(),
                  'end_at': pilihanBaru
                      .add(const Duration(hours: 1))
                      .toIso8601String(),
                  'status': date == tanggalApi(lusa)
                      ? 'unavailable'
                      : 'available',
                },
            ],
          });
        }
        return http.Response(
          'null',
          200,
          request: r,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await t.pumpWidget(
      MaterialApp(
        home: AdminDetail(db: db, id: 'visit'),
      ),
    );
    await t.pumpAndSettle();
    await ketukTerlihat(t, find.text('Ajukan perubahan jadwal'));
    final kalender = find
        .byWidgetPredicate((w) => w is OutlinedButton && w.child != null)
        .first;
    final saatIni = find.widgetWithText(ChoiceChip, jamWib(awal));
    final tersedia = find.widgetWithText(ChoiceChip, jamWib(pilihanBaru));
    expect(t.widget<ChoiceChip>(saatIni).onSelected, isNull);
    expect(
      t.widget<Text>(find.text(jamWib(awal))).style?.decoration,
      TextDecoration.none,
    );
    expect(t.getSize(tersedia).height, t.getSize(saatIni).height);
    await ketukTerlihat(t, tersedia);
    final lanjut = find.widgetWithText(FilledButton, 'Tinjau pilihan');
    expect(t.widget<FilledButton>(lanjut).onPressed, isNotNull);
    await ketukTerlihat(t, kalender);
    await ketukTerlihat(
      t,
      find.text(
        MaterialLocalizations.of(t.element(find.byType(DatePickerDialog)))
            .cancelButtonLabel,
      ),
    );
    expect(tanggalDiminta.length, 1);
    expect(t.widget<FilledButton>(lanjut).onPressed, isNotNull);
    await ketukTerlihat(t, kalender);
    if (hari.month != besok.month) {
      await ketukTerlihat(t, find.byIcon(Icons.chevron_right).last);
    }
    await ketukTerlihat(t, find.text('${besok.day}').hitTestable().last);
    await t.tap(find.text('OK'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 350));
    expect(tanggalDiminta.last, tanggalApi(besok));
    expect(
      find.widgetWithText(OutlinedButton, tanggalKlinik(besok)),
      findsOneWidget,
    );
    expect(find.text('Memuat jam praktik…'), findsOneWidget);
    expect(t.widget<FilledButton>(lanjut).onPressed, isNull);
    // Pilih tanggal lain sebelum jawaban hari sebelumnya sampai.
    await t.tap(kalender);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    if (besok.month != lusa.month) {
      await t.tap(find.byIcon(Icons.chevron_right).last);
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
    }
    await t.tap(find.text('${lusa.day}').hitTestable().last);
    await t.pump();
    await t.tap(find.text('OK'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(tanggalDiminta.last, tanggalApi(lusa));
    expect(find.text('Coba lagi'), findsOneWidget);
    cobaUlang = true;
    await ketukTerlihat(t, find.text('Coba lagi'));
    expect(find.textContaining('Semua jam pada tanggal ini'), findsOneWidget);
    menunggu.complete();
    await t.pumpAndSettle();
    expect(
      find.widgetWithText(OutlinedButton, tanggalKlinik(lusa)),
      findsOneWidget,
    );
    expect(find.textContaining('Semua jam pada tanggal ini'), findsOneWidget);
    await ketukTerlihat(t, kalender);
    if (besok.month != lusa.month) {
      await ketukTerlihat(t, find.byIcon(Icons.chevron_left).first);
    }
    await ketukTerlihat(t, find.text('${besok.day}').hitTestable().last);
    await ketukTerlihat(t, find.text('OK'));
    expect(find.textContaining('Tidak ada jam praktik'), findsOneWidget);
  });

  testWidgets('Penutupan interval menerima jam ketik yang valid dalam WIB', (
    t,
  ) async {
    final requests = <Map<String, dynamic>>[];
    final db = await clientUji(
      t,
      MockClient((r) async {
        expect(r.url.path, endsWith('/closure_preview'));
        requests.add(Map<String, dynamic>.from(jsonDecode(r.body) as Map));
        return jsonResponse(r, []);
      }),
    );
    await t.pumpWidget(
      MaterialApp(
        home: TutupPraktik(
          db: db,
          dokter: const [
            {'id': 7, 'name': 'drg. Demo', 'is_active': true},
          ],
        ),
      ),
    );
    await ketukTerlihat(t, find.text('Dokter'));
    await ketukTerlihat(t, find.text('drg. Demo').last);
    final mulai = find.widgetWithText(TextField, 'Jam mulai');
    final selesai = find.widgetWithText(TextField, 'Jam selesai');
    final periksa = find.widgetWithText(
      FilledButton,
      'Periksa reservasi terdampak',
    );
    await t.enterText(
      find.widgetWithText(TextField, 'Alasan untuk pasien'),
      'Dokter berhalangan',
    );
    await t.enterText(mulai, '2561');
    await t.pump();
    expect(find.text('Gunakan jam 00:00–23:59'), findsOneWidget);
    expect(t.widget<FilledButton>(periksa).onPressed, isNull);
    await t.enterText(mulai, '0930');
    await t.enterText(selesai, '09:00');
    await t.pump();
    expect(find.text('Harus setelah jam mulai'), findsOneWidget);
    expect(t.widget<FilledButton>(periksa).onPressed, isNull);
    await t.enterText(selesai, '10:15');
    await t.pump();
    await t.ensureVisible(periksa);
    await t.tap(periksa);
    await t.pump();
    await t.pump(const Duration(milliseconds: 350));
    expect(requests.single['p_doctor'], 7);
    expect(requests.single['p_start'], endsWith('T02:30:00.000Z'));
    expect(requests.single['p_end'], endsWith('T03:15:00.000Z'));
    expect(find.textContaining('09:30–10:15 WIB'), findsOneWidget);
    expect(find.text('Tidak ada reservasi terdampak.'), findsOneWidget);
  });
}
