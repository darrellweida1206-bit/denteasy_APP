import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_reservasi.dart';
import 'model_reservasi.dart';
import 'reservasi_pasien_page.dart';
import 'supabase_service.dart';

bool get androidPush =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Setiap sesi berbagi satu langganan dengan daftar, agenda dan detail yang terbuka.
class SinyalJadwal extends InheritedWidget {
  const SinyalJadwal({super.key, required this.aliran, required super.child});
  final StreamController<String> aliran;
  static SinyalJadwal? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SinyalJadwal>();
  @override
  bool updateShouldNotify(SinyalJadwal oldWidget) => aliran != oldWidget.aliran;
}

mixin DetailJadwalAktif<T extends StatefulWidget> on State<T> {
  String get idKunjungan;
  void perbaruiKunjungan();
  StreamController<String>? sumber;
  StreamSubscription<String>? pantauan;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final baru = SinyalJadwal.of(context)?.aliran;
    if (baru == sumber) return;
    pantauan?.cancel();
    sumber = baru;
    pantauan = baru?.stream.listen((id) {
      if (mounted && id == idKunjungan) perbaruiKunjungan();
    });
  }

  @override
  void dispose() {
    pantauan?.cancel();
    super.dispose();
  }
}

mixin NotifikasiJadwal<T extends StatefulWidget> on State<T> {
  KotakPasien get kotak;
  OverlayEntry? banner;
  Timer? timerBanner;
  void tutupNotifikasi() {
    timerBanner?.cancel();
    banner?.remove();
    banner?.dispose();
    banner = null;
  }

  void peristiwaJadwal(Map<String, dynamic> row) {
    if (!mounted) return;
    final sendiri = row['actor_id'] == kotak.api.userId;
    final id = row['reservation_id'] as String?;
    if (id != null) SinyalJadwal.of(context)?.aliran.add(id);
    if (sendiri || row['read_at'] != null) return;
    final overlay = Navigator.of(context, rootNavigator: true).overlay;
    if (overlay == null) return;
    tutupNotifikasi();
    banner = OverlayEntry(
      builder: (_) => BannerKunjungan(
        jenis: row['kind'],
        pesan: row['message'],
        tutup: tutupNotifikasi,
        lihat: () {
          tutupNotifikasi();
          bukaPemberitahuan(context, kotak, row['id']);
        },
      ),
    );
    overlay.insert(banner!);
    timerBanner = Timer(const Duration(seconds: 10), tutupNotifikasi);
  }

  Widget lonceng() => ListenableBuilder(
    listenable: kotak,
    builder: (c, _) => IconButton(
      tooltip: 'Notifikasi',
      onPressed: () => Navigator.push(
        c,
        MaterialPageRoute(builder: (_) => NotifikasiPage(kotak: kotak)),
      ),
      icon: Badge(
        isLabelVisible: kotak.belumDibaca > 0,
        label: Text('${kotak.belumDibaca}'),
        child: const Icon(Icons.notifications_outlined),
      ),
    ),
  );
  @override
  void dispose() {
    tutupNotifikasi();
    kotak.dispose();
    super.dispose();
  }
}

class KotakPasien extends ChangeNotifier with WidgetsBindingObserver {
  KotakPasien(this.api, this.onBaru, this.onTapPush, {this.admin = false});
  final bool admin;
  final SupabaseService api;
  final void Function(Map<String, dynamic>) onBaru;
  final void Function(String) onTapPush;
  List<Map<String, dynamic>> daftar = [];
  final terlihat = <String>{};
  bool awal = true, gagal = false, memuat = false, selesai = false;
  final mulai = DateTime.now().toUtc();
  bool? pengingat;
  Timer? timer;
  RealtimeChannel? saluran;
  bool realtimeAktif = false;
  final masukSaatMuat = <String, Map<String, dynamic>>{};
  int putaran = 0;
  void sinkronkan(Timer _) {
    // A transaction can commit after a newer event was already fetched.
    putaran++;
    if (!realtimeAktif || putaran % 8 == 0) {
      unawaited(muat(lengkap: putaran % 8 == 0));
    }
  }

  bool get aktif => !selesai && api.supabase.auth.currentUser?.id == api.userId;
  int get belumDibaca => daftar.where((r) => r['read_at'] == null).length;
  StreamSubscription<String>? rotasi;
  StreamSubscription<RemoteMessage>? pesanPush, ketukPush;
  String? token;
  bool melepas = false;
  Future<void> antreToken = Future.value();
  bool firebaseSiap = false;
  void mulaiPantau() {
    WidgetsBinding.instance.addObserver(this);
    unawaited(muat());
    langgananNotifikasi();
    timer = Timer.periodic(const Duration(seconds: 8), sinkronkan);
    if (!admin && androidPush) unawaited(siapkanPush());
  }

  void langgananNotifikasi() {
    saluran = api.supabase
        .channel('notifikasi:${api.userId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'visit_notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: api.userId,
          ),
          callback: (payload) => terimaRealtime(payload.newRecord),
        )
        .subscribe((status, _) {
          if (!aktif) return;
          realtimeAktif = status == RealtimeSubscribeStatus.subscribed;
          if (realtimeAktif) unawaited(muat());
        });
  }

  void terimaRealtime(Map<String, dynamic> row) {
    if (!aktif || row['user_id'] != api.userId || row['id'] is! String) return;
    final id = row['id'] as String;
    if (daftar.any((item) => item['id'] == id)) return;
    if (memuat) masukSaatMuat[id] = row;
    daftar = [row, ...daftar]..sort(urutkanNotifikasi);
    if (terlihat.add(id)) onBaru(row);
    notifyListeners();
  }

  int urutkanNotifikasi(Map<String, dynamic> a, Map<String, dynamic> b) {
    final urutan = DateTime.parse(b['created_at'])
        .compareTo(DateTime.parse(a['created_at']));
    return urutan == 0 ? (a['id'] as String).compareTo(b['id']) : urutan;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) return;
    timer?.cancel();
    if (state == AppLifecycleState.resumed && aktif) {
      unawaited(muat());
      timer = Timer.periodic(const Duration(seconds: 8), sinkronkan);
    }
  }

  Future<void> muat({bool lengkap = true}) async {
    if (!aktif || memuat) return;
    memuat = true;
    try {
      final rows = <Map<String, dynamic>>[];
      for (int start = 0; ; start += 100) {
        final query = api.supabase
            .from('visit_notifications')
            .select()
            .eq('user_id', api.userId);
        final sejak = !lengkap && daftar.isNotEmpty
            ? daftar.first['created_at'] as String
            : null;
        final batch =
            await (sejak == null ? query : query.gte('created_at', sejak))
                .order('created_at', ascending: false)
                .order('id')
                .range(start, start + 99);
        if (!aktif) return;
        rows.addAll(batch);
        if (batch.length < 100) break;
      }
      final hasil = {
        if (!lengkap)
          for (final r in daftar) r['id']: r,
        for (final r in rows) r['id']: r,
        for (final e in masukSaatMuat.entries)
          if (e.value['read_at'] != null || !rows.any((r) => r['id'] == e.key))
            e.key: e.value,
      };
      daftar = hasil.values.toList()..sort(urutkanNotifikasi);
      gagal = false;
      for (final r in rows.reversed) {
        if (terlihat.add(r['id']) &&
            (!awal || DateTime.parse(r['created_at']).isAfter(mulai))) {
          onBaru(r);
        }
      }
      awal = false;
    } catch (_) {
      if (aktif) gagal = true;
    } finally {
      memuat = false;
      masukSaatMuat.clear();
      if (aktif) notifyListeners();
    }
  }

  Future<void> siapkanPush() async {
    try {
      await Firebase.initializeApp();
      if (!aktif) return;
      firebaseSiap = true;
      notifyListeners();
      final fcm = FirebaseMessaging.instance;
      final user = await fcm.getNotificationSettings();
      if (!aktif) return;
      // HTTP v1 mengirim ke registration token pada message.token.
      // ignore: deprecated_member_use
      rotasi = fcm.onTokenRefresh.listen(
        (t) => daftarkan(t).catchError((_) {}),
        onError: (_) {},
      );
      pesanPush = FirebaseMessaging.onMessage.listen((_) {
        if (aktif) muat();
      });
      ketukPush = FirebaseMessaging.onMessageOpenedApp.listen((r) {
        if (aktif && r.data['notice_id'] is String) {
          onTapPush(r.data['notice_id']);
        }
      });
      final initial = await fcm.getInitialMessage();
      if (aktif && initial?.data['notice_id'] is String) {
        onTapPush(initial!.data['notice_id']);
      }
      if (aktif && user.authorizationStatus == AuthorizationStatus.authorized) {
        // Gunakan token FCM yang sama dengan tujuan pada worker HTTP v1.
        // ignore: deprecated_member_use
        final t = await fcm.getToken();
        if (t != null) await daftarkan(t);
      }
    } catch (_) {
      /* Kotak masuk tetap dapat dipakai tanpa konfigurasi Firebase. */
    }
  }

  Future<void> daftarkan(String t) {
    final berikut = antreToken.then((_) => simpanToken(t));
    antreToken = berikut.catchError((_) {});
    return berikut;
  }

  Future<void> simpanToken(String t) async {
    if (!aktif || melepas) return;
    final lama = token;
    await api.supabase.rpc(
      'visit_device',
      params: {'p_token': t, 'p_enable': true},
    );
    if (!aktif) return;
    token = t;
    if (lama != null && lama != t) {
      await api.supabase.rpc(
        'visit_device',
        params: {'p_token': lama, 'p_enable': false},
      );
    }
  }

  Future<String> mintaPush() async {
    if (!firebaseSiap) {
      return 'Konfigurasi Firebase perangkat ini belum tersedia.';
    }
    final fcm = FirebaseMessaging.instance;
    final izin = await fcm.requestPermission();
    if (izin.authorizationStatus != AuthorizationStatus.authorized) {
      return 'Izin notifikasi belum diberikan. Kotak masuk tetap tersedia.';
    }
    // Gunakan token FCM yang sama dengan tujuan pada worker HTTP v1.
    // ignore: deprecated_member_use
    final t = await fcm.getToken();
    if (t == null) return 'Token perangkat belum tersedia. Coba lagi.';
    await daftarkan(t);
    return 'Perangkat terdaftar untuk notifikasi.';
  }

  Future<void> preferensi([bool? nilai]) async {
    final hasil = await api.supabase.rpc(
      'visit_reminders',
      params: {'p_enabled': nilai},
    );
    if (aktif) {
      pengingat = hasil as bool;
      notifyListeners();
    }
  }

  Future<Map<String, dynamic>?> baca(String id) async {
    final row = await api.supabase
        .from('visit_notifications')
        .select()
        .eq('user_id', api.userId)
        .eq('id', id)
        .maybeSingle();
    if (!aktif || row == null) return null;
    await api.supabase.rpc('read_visit_notice', params: {'p_id': id});
    if (!aktif) return null;
    final dibaca = {
      ...row,
      'read_at': row['read_at'] ?? DateTime.now().toUtc().toIso8601String(),
    };
    if (memuat) masukSaatMuat[id] = dibaca;
    daftar = [
      for (final r in daftar)
        if (r['id'] == id) dibaca else r,
    ];
    notifyListeners();
    await muat();
    return aktif ? dibaca : null;
  }

  Future<void> sebelumLogout() async {
    if (!androidPush || !firebaseSiap) return;
    melepas = true;
    try {
      await antreToken;
      final t = token;
      // Invalidate even after the user has disabled permission in Android Settings.
      bool dilepas = false;
      if (t != null) {
        try {
          await api.supabase.rpc(
            'visit_device',
            params: {'p_token': t, 'p_enable': false},
          );
          dilepas = true;
        } catch (_) {
          /* Try invalidating at FCM instead. */
        }
      }
      try {
        await FirebaseMessaging.instance.unregister();
      } catch (_) {
        if (t != null && !dilepas) rethrow;
      }
      token = null;
    } finally {
      melepas = false;
    }
  }

  @override
  void dispose() {
    selesai = true;
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    final channel = saluran;
    if (channel != null) unawaited(api.supabase.removeChannel(channel));
    rotasi?.cancel();
    pesanPush?.cancel();
    ketukPush?.cancel();
    super.dispose();
  }
}

Future<void> bukaPemberitahuan(
  BuildContext context,
  KotakPasien kotak,
  String id,
) async {
  try {
    final row = await kotak.baca(id);
    if (context.mounted && row != null && kotak.aktif) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => kotak.admin
              ? AdminDetail(
                  db: kotak.api.supabase,
                  id: row['reservation_id'],
                  asalUsulan: asalUsulan(row),
                )
              : DetailReservasiPage(
                  api: kotak.api,
                  id: row['reservation_id'],
                  asalUsulan: asalUsulan(row),
                ),
        ),
      );
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Notifikasi gagal dibuka. Coba lagi dari kotak masuk.'),
        ),
      );
    }
  }
}

String? asalUsulan(Map<String, dynamic> row) {
  if (row['kind'] != 'proposal') return null;
  final bagian = (row['event_key'] as String?)?.split('/');
  return bagian != null && bagian.length >= 2 ? bagian[1] : null;
}

class NotifikasiPage extends StatefulWidget {
  const NotifikasiPage({super.key, required this.kotak});
  final KotakPasien kotak;
  @override
  State<NotifikasiPage> createState() => _NotifikasiPageState();
}

class _NotifikasiPageState extends State<NotifikasiPage> {
  String? pesan;
  @override
  void initState() {
    super.initState();
    widget.kotak.muat();
    if (!widget.kotak.admin) {
      widget.kotak.preferensi().catchError((_) {
        if (mounted) setState(() => pesan = 'Preferensi belum dapat dimuat.');
      });
    }
  }

  Future<void> atur(Future<String> Function() aksi) async {
    try {
      final teks = await aksi();
      if (mounted) setState(() => pesan = teks);
    } catch (_) {
      if (mounted) {
        setState(() => pesan = 'Pengaturan gagal disimpan. Coba lagi.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final kotak = widget.kotak;
    return Scaffold(
      appBar: AppBar(title: const Text('Notifikasi')),
      body: ListenableBuilder(
        listenable: kotak,
        builder: (c, _) => RefreshIndicator(
          onRefresh: kotak.muat,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              if (!kotak.admin && androidPush)
                OutlinedButton.icon(
                  onPressed: () => atur(kotak.mintaPush),
                  icon: const Icon(Icons.notifications_active_outlined),
                  label: const Text('Aktifkan notifikasi Android'),
                ),
              if (!kotak.admin)
                SwitchListTile(
                  title: const Text('Ingatkan sehari sebelum kunjungan'),
                  value: kotak.pengingat ?? false,
                  onChanged: kotak.pengingat == null
                      ? null
                      : (v) => atur(() async {
                          await kotak.preferensi(v);
                          return 'Preferensi disimpan.';
                        }),
                ),
              if (pesan != null) Text(pesan!),
              const Divider(),
              if (kotak.gagal)
                TextButton(
                  onPressed: kotak.muat,
                  child: const Text('Notifikasi gagal dimuat. Coba lagi'),
                )
              else if (kotak.awal)
                const LinearProgressIndicator()
              else if (kotak.daftar.isEmpty)
                const Text('Belum ada notifikasi.'),
              for (final n in kotak.daftar)
                ListTile(
                  leading: Icon(
                    n['read_at'] == null
                        ? Icons.mark_email_unread_outlined
                        : Icons.drafts_outlined,
                  ),
                  title: Text(n['message']),
                  subtitle: Text(
                    '${tanggalKlinik(waktuWib(DateTime.parse(n["created_at"])))} · ${jamWib(DateTime.parse(n["created_at"]))} WIB',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => bukaPemberitahuan(context, kotak, n['id']),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class BannerKunjungan extends StatelessWidget {
  const BannerKunjungan({
    super.key,
    required this.jenis,
    required this.pesan,
    required this.lihat,
    required this.tutup,
  });

  final String? jenis;
  final String pesan;
  final VoidCallback lihat;
  final VoidCallback tutup;

  @override
  Widget build(BuildContext context) {
    final (judul, ikon) = switch (jenis) {
      'booking' => ('Reservasi baru', Icons.event_available_outlined),
      'decision' => ('Jawaban usulan jadwal', Icons.event_note_outlined),
      'cancel' => ('Kunjungan dibatalkan', Icons.event_busy_outlined),
      'proposal' => ('Usulan perubahan jadwal', Icons.event_available_outlined),
      'move' => ('Jadwal diperbarui', Icons.edit_calendar_outlined),
      'reminder' => ('Pengingat kunjungan', Icons.schedule_outlined),
      _ => ('Pembaruan kunjungan', Icons.notifications_outlined),
    };
    final tema = Theme.of(context);
    final warna = tema.colorScheme;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        minimum: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Semantics(
              liveRegion: true,
              child: Material(
                color: warna.surface,
                elevation: 8,
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 4, 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Icon(ikon, color: warna.primary),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(judul, style: tema.textTheme.titleMedium),
                              Text(
                                pesan,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                              ),
                              TextButton(
                                onPressed: lihat,
                                child: const Text('Lihat detail'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Tutup notifikasi',
                        onPressed: tutup,
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
