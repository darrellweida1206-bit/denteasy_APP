@TestOn('vm')
library;

// Push Android admin dan regresi pasien dengan Firebase serta server tiruan.
import 'dart:async';
import 'dart:convert';

import 'package:firebase_core_platform_interface/test.dart';
import 'package:firebase_messaging_platform_interface/firebase_messaging_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uts_moprog/admin_reservasi.dart';
import 'package:uts_moprog/main.dart';
import 'package:uts_moprog/notifikasi.dart';
import 'package:uts_moprog/supabase_service.dart';

import 'widget_test.dart'
    show KoneksiNotifikasiUji, clientUji, jsonResponse, pasienA, sesi;

final adminA = {'id': 'admin-a', 'email': 'admin.a@example.com'};
final adminB = {'id': 'admin-b', 'email': 'admin.b@example.com'};
const tokenAwal = 'token-perangkat-uji-0000000001';
const tokenBaru = 'token-perangkat-uji-0000000002';
const saklar = 'Notifikasi push Android';

NotificationSettings pengaturan(AuthorizationStatus status) =>
    NotificationSettings(
      alert: AppleNotificationSetting.notSupported,
      announcement: AppleNotificationSetting.notSupported,
      authorizationStatus: status,
      badge: AppleNotificationSetting.notSupported,
      carPlay: AppleNotificationSetting.notSupported,
      lockScreen: AppleNotificationSetting.notSupported,
      notificationCenter: AppleNotificationSetting.notSupported,
      showPreviews: AppleShowPreviewSetting.notSupported,
      timeSensitive: AppleNotificationSetting.notSupported,
      criticalAlert: AppleNotificationSetting.notSupported,
      sound: AppleNotificationSetting.notSupported,
      providesAppNotificationSettings: AppleNotificationSetting.notSupported,
    );

class FcmUji extends FirebaseMessagingPlatform with MockPlatformInterfaceMixin {
  AuthorizationStatus izin = AuthorizationStatus.denied;
  AuthorizationStatus jawaban = AuthorizationStatus.authorized;
  String token = tokenAwal;
  RemoteMessage? awal;
  int permintaanIzin = 0, dilepas = 0;
  final rotasi = StreamController<String>.broadcast();

  void ulang() {
    izin = AuthorizationStatus.denied;
    jawaban = AuthorizationStatus.authorized;
    token = tokenAwal;
    awal = null;
    permintaanIzin = dilepas = 0;
  }

  @override
  FirebaseMessagingPlatform delegateFor({required app}) => this;
  @override
  FirebaseMessagingPlatform setInitialValues({bool? isAutoInitEnabled}) => this;
  @override
  Future<NotificationSettings> getNotificationSettings() async =>
      pengaturan(izin);
  @override
  Future<NotificationSettings> requestPermission({
    bool alert = true,
    bool announcement = false,
    bool badge = true,
    bool carPlay = false,
    bool criticalAlert = false,
    bool provisional = false,
    bool sound = true,
    bool providesAppNotificationSettings = false,
  }) async {
    permintaanIzin++;
    return pengaturan(izin = jawaban);
  }

  @override
  Future<String?> getToken({
    String? vapidKey,
    String? serviceWorkerScriptPath,
  }) async => token;
  @override
  Stream<String> get onTokenRefresh => rotasi.stream;
  @override
  Future<RemoteMessage?> getInitialMessage() async {
    final pesan = awal;
    awal = null;
    return pesan;
  }

  @override
  Future<void> unregister() async => dilepas++;
}

/// Server tiruan yang mencatat pendaftaran perangkat dan urutan logout.
class ServerUji {
  ServerUji(this.akun, {this.admin = true});
  Map<String, String> akun;
  bool admin, reservasiTersedia = true, tolakDaftar = false;
  final perangkat = <String>[];
  final log = <String>[];
  final notifikasi = <Map<String, dynamic>>[];

  late final client = MockClient((r) async {
    final path = r.url.path;
    if (path == '/auth/v1/token') return jsonResponse(r, sesi(akun));
    if (path == '/auth/v1/logout') {
      log.add('logout');
      return http.Response('', 204, request: r);
    }
    if (path.endsWith('/is_clinic_admin')) return jsonResponse(r, admin);
    if (path.endsWith('/visit_device')) {
      final body = jsonDecode(r.body) as Map<String, dynamic>;
      if (tolakDaftar) {
        return jsonResponse(r, {'message': 'gagal'}, 500);
      }
      final aksi =
          '${akun['id']} ${body['p_enable'] ? '+' : '-'}${body['p_token']}';
      perangkat.add(aksi);
      log.add(aksi);
      return http.Response('', 204, request: r);
    }
    if (path.endsWith('/read_visit_notice')) {
      return http.Response('', 204, request: r);
    }
    if (path.endsWith('/visit_notifications')) {
      final id = r.url.queryParameters['id'];
      final milik = notifikasi.where(
        (n) =>
            r.url.queryParameters['user_id'] == 'eq.${n['user_id']}' &&
            (id == null || id == 'eq.${n['id']}'),
      );
      return jsonResponse(r, milik.toList());
    }
    if (path.endsWith('/reservations') &&
        r.url.queryParameters['select'] == 'id') {
      return jsonResponse(r, [
        if (reservasiTersedia) {'id': 'visit'},
      ]);
    }
    if (path.endsWith('/profiles')) {
      return jsonResponse(r, {'show_appointment_reminder': false});
    }
    if (path.endsWith('/visit_reminders')) return jsonResponse(r, false);
    return jsonResponse(r, []);
  });

  Map<String, dynamic> pesan(String id) => {
    'id': id,
    'user_id': akun['id'],
    'kind': 'booking',
    'created_at': DateTime.now().toUtc().toIso8601String(),
    'read_at': null,
    'message': 'Reservasi baru masuk.',
    'reservation_id': 'visit',
    'for_admin': admin,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupFirebaseCoreMocks();
  final fcm = FcmUji();
  FirebaseMessagingPlatform.instance = fcm;

  setUp(() {
    fcm.ulang();
    SharedPreferences.setMockInitialValues({});
  });

  Future<SupabaseClient> masuk(WidgetTester t, ServerUji server) async {
    final client = await clientUji(t, server.client);
    await client.auth.signInWithPassword(
      email: server.akun['email']!,
      password: 'demo',
    );
    return client;
  }

  Future<KotakPasien> buka(
    SupabaseClient client,
    ServerUji server, {
    List<String>? ketukan,
  }) async {
    final kotak = KotakPasien(
      SupabaseService(client, server.akun['id']!),
      (_) {},
      (id) => ketukan?.add(id),
      admin: server.admin,
    );
    await kotak.siapkanPush();
    return kotak;
  }

  testWidgets('Admin belum memilih: tidak mendaftar dan melepas token sisa', (
    t,
  ) async {
    fcm.izin = AuthorizationStatus.authorized;
    final server = ServerUji(adminA);
    final kotak = await buka(await masuk(t, server), server);
    expect(kotak.pushAdmin, false);
    // Ambil alih lalu hapus, tidak menyisakan pendaftaran.
    expect(server.perangkat, ['admin-a +$tokenAwal', 'admin-a -$tokenAwal']);
    fcm.rotasi.add(tokenBaru);
    await t.pump();
    expect(server.perangkat.length, 2);
    expect(fcm.permintaanIzin, 0);
    kotak.dispose();
  });

  testWidgets('Izin ditolak membuat push admin tetap nonaktif', (t) async {
    fcm.jawaban = AuthorizationStatus.denied;
    final server = ServerUji(adminA);
    final kotak = await buka(await masuk(t, server), server);
    server.perangkat.clear();
    expect(await kotak.aturPushAdmin(true), contains('belum diberikan'));
    expect(kotak.pushAdmin, false);
    expect(server.perangkat, isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(kotak.kunciPushAdmin), isNull);
    kotak.dispose();
  });

  testWidgets('Aktivasi, rotasi token, penonaktifan dan kegagalan server', (
    t,
  ) async {
    final server = ServerUji(adminA);
    final kotak = await buka(await masuk(t, server), server);
    server.perangkat.clear();
    server.tolakDaftar = true;
    await expectLater(
      kotak.aturPushAdmin(true),
      throwsA(isA<PostgrestException>()),
    );
    expect(kotak.pushDipilih, false);
    server.tolakDaftar = false;
    await kotak.aturPushAdmin(true);
    expect(kotak.pushAdmin, true);
    expect(fcm.permintaanIzin, 2);
    expect(server.perangkat, ['admin-a +$tokenAwal']);
    fcm.token = tokenBaru;
    fcm.rotasi.add(tokenBaru);
    await t.pumpAndSettle();
    await kotak.antreToken;
    expect(server.perangkat.sublist(1), [
      'admin-a +$tokenBaru',
      'admin-a -$tokenAwal',
    ]);
    server.perangkat.clear();
    server.tolakDaftar = true;
    await expectLater(
      kotak.aturPushAdmin(false),
      throwsA(isA<PostgrestException>()),
    );
    expect(kotak.pushAdmin, true); // Server belum melepas perangkat.
    server.tolakDaftar = false;
    await kotak.aturPushAdmin(false);
    expect(kotak.pushAdmin, false);
    expect(server.perangkat, ['admin-a -$tokenBaru']);
    fcm.rotasi.add(tokenAwal);
    await t.pump();
    await kotak.antreToken;
    expect(server.perangkat.length, 1);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(kotak.kunciPushAdmin), false);
    kotak.dispose();
  });

  testWidgets(
    'Login ulang mendaftar lagi, admin lain tidak ikut, izin dicabut terbaca',
    (t) async {
      SharedPreferences.setMockInitialValues({'push_admin_admin-a': true});
      fcm.izin = AuthorizationStatus.authorized;
      final a = ServerUji(adminA);
      var kotak = await buka(await masuk(t, a), a);
      expect(kotak.pushAdmin, true);
      expect(a.perangkat, ['admin-a +$tokenAwal']);
      await kotak.sebelumLogout();
      expect(a.perangkat.last, 'admin-a -$tokenAwal');
      expect(fcm.dilepas, 1);
      kotak.dispose();

      final b = ServerUji(adminB);
      kotak = await buka(await masuk(t, b), b);
      expect(kotak.pushAdmin, false);
      expect(b.perangkat.last, 'admin-b -$tokenAwal');
      kotak.dispose();

      a.perangkat.clear();
      final client = await masuk(t, a);
      kotak = await buka(client, a);
      expect(a.perangkat, ['admin-a +$tokenAwal']);
      fcm.izin = AuthorizationStatus.denied;
      await kotak.segarkanPushAdmin();
      expect(kotak.pushAdmin, false);
      expect(kotak.izinDitolak, true);
      fcm.izin = AuthorizationStatus.authorized;
      await kotak.segarkanPushAdmin();
      expect(kotak.pushAdmin, true);
      kotak.dispose();
    },
  );

  testWidgets('Pesan latar depan memuat inbox dan ketukan diteruskan', (
    t,
  ) async {
    final server = ServerUji(adminA);
    fcm.awal = const RemoteMessage(data: {'notice_id': 'tutup'});
    final ketukan = <String>[];
    final kotak = await buka(await masuk(t, server), server, ketukan: ketukan);
    expect(ketukan, ['tutup']); // Aplikasi dibuka dari notifikasi.
    await kotak.muat();
    server.notifikasi.add(server.pesan('depan'));
    FirebaseMessagingPlatform.onMessage.add(const RemoteMessage());
    await t.pumpAndSettle();
    expect(kotak.belumDibaca, 1);
    FirebaseMessagingPlatform.onMessageOpenedApp.add(
      const RemoteMessage(data: {'notice_id': 'latar'}),
    );
    await t.pump();
    expect(ketukan, ['tutup', 'latar']);
    kotak.dispose();
    await t.pump();
    FirebaseMessagingPlatform.onMessageOpenedApp.add(
      const RemoteMessage(data: {'notice_id': 'sesudah'}),
    );
    await t.pump();
    expect(ketukan.length, 2);
  });

  testWidgets('Regresi pasien: izin, token, rotasi dan logout tetap sama', (
    t,
  ) async {
    final server = ServerUji(pasienA, admin: false);
    final client = await masuk(t, server);
    var kotak = await buka(client, server);
    expect(server.perangkat, isEmpty); // Tanpa izin, tidak ada pendaftaran.
    fcm.jawaban = AuthorizationStatus.denied;
    expect(await kotak.mintaPush(), contains('belum diberikan'));
    fcm.jawaban = AuthorizationStatus.authorized;
    expect(await kotak.mintaPush(), 'Perangkat terdaftar untuk notifikasi.');
    expect(server.perangkat, ['pasien-a +$tokenAwal']);
    kotak.dispose();
    server.perangkat.clear();

    kotak = await buka(client, server); // Izin sudah ada: daftar otomatis.
    expect(server.perangkat, ['pasien-a +$tokenAwal']);
    fcm.rotasi.add(tokenBaru);
    await t.pumpAndSettle();
    await kotak.antreToken;
    await kotak.segarkanPushAdmin(); // Tidak berlaku bagi pasien.
    expect(server.perangkat.sublist(1), [
      'pasien-a +$tokenBaru',
      'pasien-a -$tokenAwal',
    ]);
    await kotak.sebelumLogout();
    expect(server.perangkat.last, 'pasien-a -$tokenBaru');
    expect(fcm.dilepas, 1);
    kotak.dispose();
  });

  testWidgets(
    'Admin mengaktifkan, membuka push, keluar, lalu pasien memakai perangkat',
    (t) async {
      final server = ServerUji(adminA);
      final socket = KoneksiNotifikasiUji();
      final client = await clientUji(t, server.client, realtime: socket);
      await client.auth.signInWithPassword(
        email: adminA['email']!,
        password: 'demo',
      );
      await t.pumpWidget(Myapp(supabase: client));
      await t.pumpAndSettle();
      expect(socket.filter.single['filter'], 'user_id=eq.admin-a');

      await t.tap(find.byTooltip('Notifikasi'));
      await t.pumpAndSettle();
      expect(find.text('Aktifkan notifikasi Android'), findsNothing);
      expect(find.text('Ingatkan sehari sebelum kunjungan'), findsNothing);
      await t.tap(find.widgetWithText(SwitchListTile, saklar));
      await t.pumpAndSettle();
      expect(t.widget<SwitchListTile>(find.byType(SwitchListTile)).value, true);
      expect(find.textContaining('push admin aktif'), findsOneWidget);
      expect(server.perangkat.last, 'admin-a +$tokenAwal');
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();

      server.notifikasi.add(server.pesan('n1'));
      FirebaseMessagingPlatform.onMessageOpenedApp.add(
        const RemoteMessage(data: {'notice_id': 'n1'}),
      );
      await t.pumpAndSettle();
      expect(t.widget<AdminDetail>(find.byType(AdminDetail)).id, 'visit');
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();

      for (final id in ['n1', 'milik-akun-lain']) {
        server.reservasiTersedia = false;
        FirebaseMessagingPlatform.onMessageOpenedApp.add(
          RemoteMessage(data: {'notice_id': id}),
        );
        await t.pumpAndSettle();
        expect(find.byType(AdminDetail), findsNothing);
        expect(find.byType(NotifikasiPage), findsOneWidget);
        await t.tap(find.byType(BackButton));
        await t.pumpAndSettle();
      }

      server.log.clear();
      await t.tap(find.byTooltip('Keluar'));
      await t.pumpAndSettle();
      // Token dilepas selagi sesi admin masih sah.
      expect(server.log, ['admin-a -$tokenAwal', 'logout']);
      expect(fcm.dilepas, 1);

      server
        ..akun = pasienA
        ..admin = false
        ..perangkat.clear();
      client.realtime.heartbeatTimer?.cancel();
      await t.pumpWidget(const SizedBox.shrink());
      final pasien = await buka(await masuk(t, server), server);
      expect(server.perangkat, ['pasien-a +$tokenAwal']);
      pasien.dispose();
    },
  );
}
