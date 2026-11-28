import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:uts_moprog/main.dart';
import 'package:uts_moprog/admin_agenda.dart';
import 'package:uts_moprog/admin_foto.dart';
import 'package:uts_moprog/akun_page.dart';
import 'package:uts_moprog/denteasy_ui.dart';

final pasienA = {'id': 'pasien-a', 'email': 'pasien.a@example.com'};
final pasienB = {'id': 'pasien-b', 'email': 'pasien.b@example.com'};

http.Response jsonResponse(
  http.Request request,
  Object data, [
  int status = 200,
]) => http.Response(
  jsonEncode(data),
  status,
  request: request,
  headers: {
    'content-type': 'application/json',
    'x-supabase-api-version': '2024-01-01',
  },
);

Map<String, dynamic> sesi(Map<String, String> pasien) {
  final claims = base64Url.encode(
    utf8.encode(
      jsonEncode({
        'sub': pasien['id'],
        'exp':
            DateTime.now()
                .add(const Duration(hours: 1))
                .millisecondsSinceEpoch ~/
            1000,
      }),
    ),
  );
  return {
    'access_token': 'eyJhbGciOiJIUzI1NiJ9.$claims.signature',
    'refresh_token': 'refresh-test',
    'token_type': 'bearer',
    'user': pasien,
  };
}

Future<SupabaseClient> clientUji(
  WidgetTester tester,
  MockClient httpClient, {
  KoneksiNotifikasiUji? realtime,
}) async {
  final client = await tester.runAsync(
    () async => SupabaseClient(
      'https://denteasy.example.com',
      'sb_publishable_test',
      httpClient: httpClient,
      realtimeClientOptions: RealtimeClientOptions(
        disconnectOnEmptyChannelsAfter: Duration.zero,
        transport: (_, _) => realtime ?? KoneksiNotifikasiUji(terhubung: false),
      ),
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
    ),
  );
  addTearDown(client!.dispose);
  return client;
}

Future<void> ketukTerlihat(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      140,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
  } else {
    await tester.ensureVisible(finder);
  }
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

class PemilihFileUji extends FileSelectorPlatform {
  PemilihFileUji(this.file);

  final XFile file;

  @override
  Future<XFile?> openFile({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async => file;
}

void main() {
  test('Pemilih foto menolak berkas dengan isi yang bukan gambar', () async {
    final file = XFile.fromData(
      Uint8List.fromList([0, 1, 2]),
      name: 'foto.png',
      path: 'foto.png',
    );
    await expectLater(FotoLokal.buka(file), throwsFormatException);
  });

  testWidgets(
    'Kata sandi salah mempertahankan form masuk dan menjelaskan kegagalan',
    (tester) async {
      final client = await clientUji(
        tester,
        MockClient((request) async {
          if (request.url.path.endsWith('/token')) {
            return jsonResponse(request, {
              'code': 'invalid_credentials',
              'message': 'Invalid login credentials',
            }, 400);
          }
          return jsonResponse(request, {'login_image': fotoLayarMasuk});
        }),
      );
      await tester.pumpWidget(MaterialApp(home: LoginPage(supabase: client)));
      await tester.pumpAndSettle();
      final logoGoogle = find.byWidgetPredicate(
        (widget) =>
            widget is Image && widget.semanticLabel == 'Sign in with Google',
      );
      expect(logoGoogle, findsOneWidget);
      final tombolGoogle = find.ancestor(
        of: logoGoogle,
        matching: find.byType(TextButton),
      );
      expect(tester.widget<TextButton>(tombolGoogle).onPressed, isNotNull);
      await tester.enterText(
        find.byType(TextFormField).first,
        'uji@example.com',
      );
      await tester.enterText(find.byType(TextFormField).last, 'pengujian');
      await ketukTerlihat(tester, find.widgetWithText(FilledButton, 'Masuk'));
      expect(find.text('Email atau kata sandi keliru.'), findsOneWidget);
      expect(client.auth.currentSession, isNull);
    },
  );

  testWidgets('Akun petugas membuka praktik dan mengganti foto pelanggan', (
    tester,
  ) async {
    Map<String, dynamic>? perubahanFoto;
    String? pathUnggah;
    final asli = FileSelectorPlatform.instance;
    // PNG 1 × 1 agar pengujian upload tidak bergantung pada asset bundle.
    final gambar = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGNg'
      'KHgAAAHEAVEDPaI0AAAAAElFTkSuQmCC',
    );
    FileSelectorPlatform.instance = PemilihFileUji(
      XFile.fromData(
        gambar,
        name: 'Foto Klinik.png',
        path: 'Foto Klinik.png',
      ),
    );
    addTearDown(() => FileSelectorPlatform.instance = asli);
    final mulai = DateTime.now().toUtc().subtract(const Duration(days: 1));
    final booking = {
      'doctor_id': 1,
      'doctor_name': 'drg. Demo',
      'start_at': mulai.toIso8601String(),
      'end_at': mulai.add(const Duration(minutes: 30)).toIso8601String(),
      'total_price': 100000,
      'deposit_amount': 30000,
      'remaining_amount': 70000,
    };
    final client = await clientUji(
      tester,
      MockClient((request) async {
        if (request.url.path.startsWith(
          '/storage/v1/object/customer-photos/',
        )) {
          pathUnggah = request.url.path;
          expect(request.method, 'POST');
          expect(
            utf8.decode(request.bodyBytes, allowMalformed: true),
            contains('image/png'),
          );
          return jsonResponse(request, {'Key': request.url.path});
        }
        switch (request.url.path) {
          case '/auth/v1/token':
            return jsonResponse(request, sesi(pasienA));
          case '/rest/v1/rpc/is_clinic_admin':
            return jsonResponse(request, true);
          case '/rest/v1/reservations':
            return jsonResponse(request, [
              {
                ...booking,
                'id': 'lama',
                'booking_code': 'DENT-LAMA',
                'status': 'confirmed',
                'profiles': {'full_name': 'Pasien Lama'},
              },
              {
                ...booking,
                'id': 'batal',
                'booking_code': 'DENT-BATAL',
                'status': 'cancelled',
                'profiles': {'full_name': 'Pasien Batal'},
              },
            ]);
          case '/rest/v1/services':
            return jsonResponse(request, []);
          case '/rest/v1/customer_images':
            if (request.method == 'PATCH') {
              perubahanFoto = jsonDecode(request.body) as Map<String, dynamic>;
              return jsonResponse(request, {'id': true});
            }
            return jsonResponse(request, {
              'welcome_image': fotoLayarAwal,
              'login_image': fotoLayarMasuk,
            });
          case '/rest/v1/doctors':
            return jsonResponse(request, [
              {'id': 1, 'name': 'drg. Demo', 'is_active': true},
            ]);
          default:
            throw StateError(request.url.path);
        }
      }),
    );
    await client.auth.signInWithPassword(
      email: pasienA['email']!,
      password: 'password-demo',
    );
    await tester.pumpWidget(Myapp(supabase: client));
    await tester.pumpAndSettle();
    expect(find.text('Jadwal kunjungan'), findsOneWidget);
    expect(find.byType(RingkasanStatusAgenda), findsOneWidget);
    await ketukTerlihat(tester, find.text('Reservasi'));
    expect(
      find.text('Jadwal lewat · hasil kunjungan belum dicatat'),
      findsOneWidget,
    );
    final filter = find.widgetWithText(
      DropdownButtonFormField<String>,
      'Status',
    );
    await ketukTerlihat(tester, filter);
    expect(find.text('Jadwal telah berlalu'), findsNothing);
    expect(find.text('Selesai'), findsOneWidget);
    await ketukTerlihat(tester, find.text('Dibatalkan').last);
    expect(find.text('Pasien Lama'), findsNothing);
    expect(find.text('Pasien Batal'), findsOneWidget);
    await tester.tap(find.text('Praktik'));
    await tester.pumpAndSettle();
    expect(find.text('drg. Demo'), findsOneWidget);
    expect(find.text('Tambah dokter'), findsOneWidget);
    await ketukTerlihat(tester, find.text('Katalog'));
    await ketukTerlihat(tester, find.text('Foto layar awal dan login'));
    expect(find.text('gigi.png'), findsOneWidget);
    await tester.runAsync(() async {
      final tombol = find.text('Pilih file foto').first;
      await tester.ensureVisible(tombol);
      await tester.tap(tombol);
      for (
        var i = 0;
        i < 100 && find.text('Foto Klinik.png').evaluate().isEmpty;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    expect(find.text('Foto Klinik.png'), findsOneWidget);
    expect(
      tester
          .widgetList<Image>(find.byType(Image))
          .any((image) => image.image is ResizeImage),
      true,
    );
    expect(pathUnggah, isNull);
    final tombolSimpan = find.text('Simpan foto');
    await tester.ensureVisible(tombolSimpan);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(tombolSimpan);
      for (var i = 0; i < 100 && perubahanFoto == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(
      pathUnggah,
      matches(
        r'^/storage/v1/object/customer-photos/[0-9a-f-]{36}/Foto_Klinik[.]png$',
      ),
      reason: tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data)
          .join(', '),
    );
    expect(perubahanFoto, {
      'welcome_image':
          'https://denteasy.example.com${pathUnggah!.replaceFirst('/object/', '/object/public/')}',
    });
  });
  testWidgets('Tanpa konfigurasi, halaman privat tidak tampil', (tester) async {
    await tester.pumpWidget(
      const Myapp(pesanSetup: 'Isi konfigurasi Supabase.'),
    );
    expect(find.text('Isi konfigurasi Supabase.'), findsOneWidget);
    expect(find.byType(BottomNavigationBar), findsNothing);
  });

  testWidgets(
    'Registrasi tanpa sesi meminta konfirmasi dan menyediakan form masuk',
    (tester) async {
      Map<String, dynamic>? dataDaftar;
      final client = await clientUji(
        tester,
        MockClient((request) async {
          if (request.url.path == '/rest/v1/customer_images') {
            return jsonResponse(request, {
              'welcome_image': 'assets/cabut.png',
              'login_image': fotoLayarMasuk,
            });
          }
          expect(request.url.path, '/auth/v1/signup');
          dataDaftar = jsonDecode(request.body) as Map<String, dynamic>;
          return jsonResponse(request, pasienA);
        }),
      );
      await tester.pumpWidget(Myapp(supabase: client));
      await tester.pumpAndSettle();
      expect(
        tester.widget<FotoDentEasy>(find.byType(FotoDentEasy)).foto,
        'assets/cabut.png',
      );
      await tester.tap(find.text('Daftar'));
      await tester.pumpAndSettle();
      await ketukTerlihat(tester, find.text('Sudah punya akun?'));
      expect(find.text('Daftar akun DentEasy'), findsOneWidget);
      await ketukTerlihat(tester, find.widgetWithText(TextButton, 'Masuk'));
      expect(find.text('Masuk ke DentEasy'), findsOneWidget);
      await ketukTerlihat(tester, find.byType(BackButton));
      await ketukTerlihat(tester, find.text('Daftar'));

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Pasien A');
      await tester.enterText(fields.at(1), '081234567890');
      await tester.enterText(fields.at(2), pasienA['email']!);
      await tester.enterText(fields.at(3), 'password-demo');
      await tester.ensureVisible(find.text('Daftar'));
      await tester.tap(find.text('Daftar'));
      await tester.pumpAndSettle();

      expect(dataDaftar?['data'], {
        'full_name': 'Pasien A',
        'phone': '081234567890',
      });
      expect(find.text('Masuk ke DentEasy'), findsOneWidget);
      expect(
        tester.widget<FotoDentEasy>(find.byType(FotoDentEasy)).foto,
        fotoLayarMasuk,
      );
      expect(find.textContaining('konfirmasi email'), findsOneWidget);
      expect(find.text(pasienA['email']!), findsOneWidget);
      expect(find.byType(BottomNavigationBar), findsNothing);
    },
  );

  testWidgets('Sesi memisahkan navigasi, profil dan keranjang dua akun', (
    tester,
  ) async {
    final profilA = <String, dynamic>{
      'full_name': 'Pasien A',
      'phone': '',
      'show_appointment_reminder': true,
    };
    final profilB = <String, dynamic>{
      'full_name': 'Pasien B',
      'phone': '',
      'show_appointment_reminder': true,
    };
    final client = await clientUji(
      tester,
      MockClient((request) async {
        switch (request.url.path) {
          case '/rest/v1/rpc/is_clinic_admin':
            return jsonResponse(request, false);
          case '/auth/v1/token':
            final data = jsonDecode(request.body) as Map<String, dynamic>;
            if (data['password'] != 'password-demo') {
              return jsonResponse(request, {
                'code': 'invalid_credentials',
                'message': 'Invalid login credentials',
              }, 400);
            }
            return jsonResponse(
              request,
              sesi(data['email'] == pasienA['email'] ? pasienA : pasienB),
            );
          case '/auth/v1/logout':
            return http.Response('', 204);
          case '/rest/v1/services':
          case '/rest/v1/cart_items':
          case '/rest/v1/reservations':
            return jsonResponse(request, []);
          case '/rest/v1/profiles':
            final profil = switch (request.url.queryParameters['id']) {
              'eq.pasien-a' => profilA,
              'eq.pasien-b' => profilB,
              _ => throw StateError('Filter pemilik profil hilang.'),
            };
            if (request.method == 'PATCH') {
              profil.addAll(jsonDecode(request.body) as Map<String, dynamic>);
              return jsonResponse(request, {
                'show_appointment_reminder':
                    profil['show_appointment_reminder'],
              });
            }
            if (request.url.queryParameters['select'] ==
                'show_appointment_reminder') {
              return jsonResponse(request, {
                'show_appointment_reminder':
                    profil['show_appointment_reminder'],
              });
            }
            return jsonResponse(request, [profil]);
          default:
            throw StateError('Endpoint tidak dikenal ${request.url.path}');
        }
      }),
    );

    Future<void> tap(Finder finder) => ketukTerlihat(tester, finder);

    Future<void> masuk(String email, String password) async {
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), email);
      await tester.enterText(fields.at(1), password);
      await tap(find.widgetWithText(FilledButton, 'Masuk'));
    }

    await tester.pumpWidget(Myapp(supabase: client));
    await tester.tap(find.text('Sudah punya akun?'));
    await tester.pumpAndSettle();
    expect(find.text('Daftar'), findsOneWidget);
    await tap(find.widgetWithText(TextButton, 'Masuk'));
    await tester.tap(find.byType(TextFormField).first);
    await tester.pump();
    expect(tester.testTextInput.isVisible, true);
    await tester.tapAt(
      tester.getBottomRight(find.byType(Scaffold)) - const Offset(8, 8),
    );
    await tester.pump();
    expect(tester.testTextInput.isVisible, false);
    await tap(find.widgetWithText(FilledButton, 'Masuk'));
    expect(find.text('Masukkan email.'), findsOneWidget);
    await masuk(pasienA['email']!, 'salah');
    expect(find.text('Email atau kata sandi keliru.'), findsOneWidget);
    await masuk(pasienA['email']!, 'password-demo');
    expect(find.text('Daftar Layanan'), findsOneWidget);

    await tester.pumpWidget(Myapp(key: UniqueKey(), supabase: client));
    await tester.pumpAndSettle();
    expect(find.text('Daftar Layanan'), findsOneWidget);

    await tap(find.byIcon(Icons.calendar_month));
    expect(
      tester
          .widget<BottomNavigationBar>(find.byType(BottomNavigationBar))
          .currentIndex,
      2,
    );
    await tap(find.byIcon(Icons.person));
    expect(find.text(pasienA['email']!), findsOneWidget);
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Nama Baru A');
    await tester.enterText(fields.at(1), '081234567890');
    await tap(find.text('Simpan profil'));
    await tap(find.byType(Switch));
    expect(profilA['full_name'], 'Nama Baru A');
    expect(profilA['phone'], '081234567890');
    expect(profilA['show_appointment_reminder'], false);
    await tap(find.byIcon(Icons.home));
    await tap(find.byIcon(Icons.person));
    expect(find.text('Nama Baru A'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, false);
    await tap(find.text('Keluar'));
    expect(find.text('Masuk ke DentEasy'), findsOneWidget);
    expect(find.byType(BottomNavigationBar), findsNothing);
    await masuk(pasienB['email']!, 'password-demo');
    await tap(find.byIcon(Icons.shopping_cart));
    expect(find.textContaining('kosong'), findsOneWidget);
    await tap(find.byIcon(Icons.person));
    expect(find.text('Pasien B'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, true);
  });

  testWidgets(
    'Katalog dan keranjang membaca API serta menyimpan pilihan menurut ID',
    (tester) async {
      final scaling = {
        'id': 21,
        'name': 'Scaling & Cleaning',
        'description': 'Pembersihan gigi.',
        'image_path': 'assets/scalling.png',
        'price': 350000,
        'duration_minutes': 45,
      };
      final tambal = {
        'id': 35,
        'name': 'Tambal Gigi',
        'description': 'Perbaikan gigi berlubang.',
        'image_path': 'assets/tambal.png',
        'price': 450000,
        'duration_minutes': 60,
      };
      final pilihan = {
        13: {'id': 13, 'name': 'Anestesi lokal', 'price': 100000},
        27: {'id': 27, 'name': 'Fluoride treatment', 'price': 120000},
      };
      final tersimpan = <int, List<int>>{};
      bool gagalKatalog = true;
      bool anestesiAktif = true;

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
              return jsonResponse(request, {
                'show_appointment_reminder': false,
              });
            case '/rest/v1/services':
              expect(filter['is_active'], 'eq.true');
              return gagalKatalog
                  ? jsonResponse(request, {
                      'message': 'Gagal memuat katalog',
                    }, 400)
                  : jsonResponse(request, [scaling, tambal]);
            case '/rest/v1/rpc/available_doctors':
              return jsonResponse(request, [
                {'id': 1, 'name': 'drg. Demo'},
              ]);
            case '/rest/v1/addons':
              expect(filter['is_active'], 'eq.true');
              return jsonResponse(request, [
                if (anestesiAktif) pilihan[13],
                pilihan[27],
              ]);
            case '/rest/v1/rpc/save_cart_item':
              final body = jsonDecode(request.body) as Map<String, dynamic>;
              final layananId = body['p_service_id'] as int;
              expect(layananId, 21);
              tersimpan[layananId] = List<int>.from(
                body['p_addon_ids'] as List,
              );
              return jsonResponse(request, 71);
            case '/rest/v1/cart_items':
              expect(filter['user_id'], 'eq.pasien-a');
              if (request.method == 'DELETE') {
                expect(filter['id'], 'eq.71');
                tersimpan.remove(21);
                return http.Response('', 204, request: request);
              }
              return jsonResponse(request, [
                for (final item in tersimpan.entries)
                  if (filter['service_id'] == null ||
                      filter['service_id'] == 'eq.${item.key}')
                    {
                      'id': 71,
                      'service_id': item.key,
                      'services': scaling,
                      'cart_item_addons': [
                        for (final id in item.value)
                          {
                            'addons': id == 13 && !anestesiAktif
                                ? null
                                : pilihan[id],
                          },
                      ],
                    },
              ]);
            default:
              throw StateError('Endpoint tidak dikenal ${request.url.path}');
          }
        }),
      );

      Future<void> tap(Finder finder) => ketukTerlihat(tester, finder);

      await client.auth.signInWithPassword(
        email: pasienA['email']!,
        password: 'password-demo',
      );
      await tester.pumpWidget(Myapp(supabase: client));
      await tester.pumpAndSettle();
      expect(find.textContaining('Katalog gagal dimuat'), findsOneWidget);
      expect(find.text('Scaling & Cleaning'), findsNothing);
      gagalKatalog = false;
      await tap(find.text('Coba lagi'));
      expect(find.text('Tambal Gigi'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '  SCALING ');
      await tester.pumpAndSettle();
      expect(find.text('Tambal Gigi'), findsNothing);
      await tap(find.text('Scaling & Cleaning'));
      expect(find.text('Pilih Dokter'), findsNothing);
      await tap(find.text('Anestesi lokal'));
      expect(find.text('Estimasi total Rp 450.000 · 45 menit'), findsOneWidget);
      await tap(find.text('Reservasi langsung'));
      expect(find.text('Estimasi durasi: 45 menit'), findsOneWidget);
      expect(tersimpan, isEmpty);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tap(find.text('Tambah ke keranjang'));
      expect(tersimpan, {
        21: [13],
      });
      await tap(find.text('Simpan perubahan'));
      expect(tersimpan, {
        21: [13],
      });
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Badge>(
              find.descendant(
                of: find.byType(BottomNavigationBar),
                matching: find.byType(Badge),
              ),
            )
            .isLabelVisible,
        true,
      );

      await tester.pumpWidget(Myapp(key: UniqueKey(), supabase: client));
      await tester.pumpAndSettle();
      await tap(find.byIcon(Icons.shopping_cart));
      expect(find.text('1 layanan dipilih'), findsOneWidget);
      final centangLayanan = find.byWidgetPredicate(
        (widget) =>
            widget is Checkbox &&
            widget.semanticLabel == 'Pilih Scaling & Cleaning',
      );
      expect(
        tester.getCenter(centangLayanan).dy,
        closeTo(tester.getCenter(find.byType(FotoDentEasy)).dy, 0.1),
      );
      expect(find.text('Estimasi total Rp 450.000 · 45 menit'), findsOneWidget);
      expect(find.text('Anestesi lokal'), findsOneWidget);

      anestesiAktif = false;
      await tap(find.byTooltip('Muat ulang keranjang'));
      expect(
        find.textContaining('Pilihan add-on telah berubah'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Pilih Jadwal'),
            )
            .onPressed,
        isNull,
      );
      await tap(find.text('Edit add-on'));
      expect(find.textContaining('Sebagian add-on lama'), findsOneWidget);
      await tap(find.text('Fluoride treatment'));
      await tap(find.text('Simpan perubahan'));
      expect(tersimpan, {
        21: [27],
      });
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Estimasi total Rp 470.000 · 45 menit'), findsOneWidget);
      await tap(find.widgetWithText(FilledButton, 'Pilih Jadwal'));
      expect(find.text('Estimasi durasi: 45 menit'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tap(find.widgetWithText(TextButton, 'Hapus'));
      await tap(find.widgetWithText(FilledButton, 'Hapus'));
      expect(tersimpan, isEmpty);
      expect(find.text('Keranjang masih kosong.'), findsOneWidget);
      expect(
        tester
            .widget<Badge>(
              find.descendant(
                of: find.byType(BottomNavigationBar),
                matching: find.byType(Badge),
              ),
            )
            .isLabelVisible,
        false,
      );
    },
  );
}

class KoneksiNotifikasiUji implements WebSocketChannel {
  KoneksiNotifikasiUji({bool terhubung = true})
    : ready = terhubung ? Future.value() : Completer<void>().future;
  final _server = StreamController<String>();
  late final _PengirimFrame _sink = _PengirimFrame(this);
  String? topik;
  String? joinRef;
  List<Map<String, dynamic>> filter = [];

  @override
  Stream<dynamic> get stream => _server.stream;

  @override
  WebSocketSink get sink => _sink;

  @override
  final Future<void> ready;

  @override
  int? get closeCode => 1000;

  @override
  String? get closeReason => null;

  @override
  String? get protocol => null;

  void balas(Object frame) {
    final msg = jsonDecode(frame as String) as List;
    final [refJoin, ref, topic, event, payload] = msg;
    final Map<String, dynamic> response = {};
    if (event == 'phx_join') {
      topik = topic as String;
      joinRef = refJoin as String?;
      final config = payload['config'] as Map;
      filter = (config['postgres_changes'] as List)
          .cast<Map<String, dynamic>>();
      response['postgres_changes'] = [
        for (final f in filter) {...f, 'id': 1},
      ];
    }
    _server.add(
      jsonEncode([
        refJoin,
        ref,
        topic,
        'phx_reply',
        {'status': 'ok', 'response': response},
      ]),
    );
  }

  void kirimNotifikasi(Map<String, dynamic> row) {
    _server.add(
      jsonEncode([
        joinRef,
        null,
        topik,
        'postgres_changes',
        {
          'ids': [1],
          'data': {
            'schema': 'public',
            'table': 'visit_notifications',
            'commit_timestamp': row['created_at'],
            'type': 'INSERT',
            'columns': [
              for (final key in row.keys) {'name': key, 'type': 'text'},
            ],
            'record': row,
          },
        },
      ]),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PengirimFrame implements WebSocketSink {
  _PengirimFrame(this.channel);
  final KoneksiNotifikasiUji channel;
  @override
  void add(Object? data) => channel.balas(data!);
  @override
  Future<void> close([int? closeCode, String? closeReason]) async {
    unawaited(channel._server.close());
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
