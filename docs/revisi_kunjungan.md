# Menjalankan revisi DentEasy

## Urutan pemasangan di proyek uji

1. Untuk instalasi baru, jalankan `schema.sql`, `seed.sql`, `upgrade_admin.sql`, `upgrade_schedule_display.sql`, `upgrade_customer_images.sql`, `upgrade_customer_photo_upload.sql`, lalu `upgrade_reservation_no_show.sql`. Pada proyek lama periksa migrasi yang sudah terpasang. Skrip dasar dan seed dipakai sekali.
2. Pada proyek uji baru, jalankan semua migrasi di folder supabase/migrations sesuai urutan nama file.
   - 20261125175517_visit_changes.sql
   - 20261126125953_visit_proposal_consent.sql
   - 20261126145515_visit_schedule_inbox.sql
   - 20261127040647_optional_visit_proposal_reason.sql
   - 20261128044011_limit_patient_reschedule.sql
   - 20261128052602_dispatch_visit_push_immediately.sql
   - 20261129090000_admin_visit_push.sql

   Di proyek Supabase DentEasy-Mobile bersama tim, seluruh migrasi di atas sudah diterapkan, termasuk batas satu kali ubah jadwal mandiri dan pengiriman push langsung.
3. Gunakan `flutter pub get` kemudian `flutter run -d chrome --web-port 7357 --dart-define-from-file=config/supabase.local.json`. Untuk Android gunakan ID perangkat pada `flutter devices` setelah `-d`. File JSON lokal berisi URL dan publishable key Supabase. Kontak WhatsApp demo adalah `6281247951402`. Untuk menggantinya tambahkan properti `"DENTEASY_WHATSAPP_NUMBER": "628…"` dengan nomor lengkap berformat internasional. String kosong menonaktifkan tombol. Nomor dapat disalin dari Bantuan. Periksa tujuan dan pesan sebelum mengirim.
4. Penerapan di proyek bersama membutuhkan persetujuan pemilik. Simpan salinan database dan catat versi migrasi sebelum penerapan.

## Login Google melalui Supabase

Gunakan jenis OAuth client **Web application** di Google Cloud. Siapkan layar persetujuan, izinkan akun penguji bila aplikasi masih Testing, dan salin callback HTTPS yang ditampilkan oleh Supabase di pengaturan provider Google ke **Authorized redirect URIs** Google. Masukkan client ID dan secret di provider Google pada Supabase. Android dan Chrome sama-sama memakai OAuth melalui browser dengan PKCE. Metode ini memakai client web di Supabase. Pendaftaran native Android OAuth client dan SHA fingerprint diperlukan bila beralih ke Google Sign-In native.

Di Supabase Auth tambahkan tujuan kembali `http://localhost:7357`, port persis yang dipakai browser kedua jika berbeda, serta `com.denteasy.app://login-callback`. Pada Android callback ditangani intent filter aplikasi. Untuk deployment web tambahkan origin HTTPS yang benar. Bila callback Google salah, periksa redirect URI pada Google. Bila kembali ke alamat web yang salah, periksa Site URL dan daftar redirect Supabase.

Gunakan **Masuk → Sign in with Google**. Untuk akun lama gunakan alamat Google terverifikasi yang sesuai lalu bandingkan UID Supabase, isi keranjang, riwayat dan hak admin. Bila email berbeda, pertahankan login lama sampai pemilik dapat mengaitkan identitas terverifikasi melalui alur resmi. Hindari memindahkan keanggotaan admin berdasarkan kesamaan nama atau email. Akses halaman admin ditentukan oleh `clinic_admins`. Akun Google pasien baru melengkapi nama dan telepon. Login kata sandi tetap tersedia selama masa uji peralihan.

## Jadwal dan pemberitahuan

- Dari detail reservasi, pasien dapat pindah atau membatalkan hingga dua jam sebelum mulai, termasuk batas tepat dua jam menurut waktu server. Di bawah batas itu tersedia WhatsApp klinik. Checkout baru menerima slot yang masih akan datang. Admin dapat membatalkan atau mengajukan perubahan sebelum jadwal mulai. Alasan wajib untuk pembatalan klinik dan opsional untuk usulan perubahan.
- Setelah migrasi batas ubah jadwal terpasang, satu kode booking hanya bisa dipindah mandiri satu kali. Perpindahan yang berhasil memakai jatah, termasuk yang tercatat sebelum migrasi. Menerima usulan klinik tidak memakai jatah. Setelah jatah habis, hubungi klinik lewat WhatsApp.
- Pemilih jadwal menampilkan semua jam praktik yang muat untuk durasi layanan. Jam terisi, lewat, dan terkena penutupan tetap terlihat dengan gaya nonaktif. Dokter dan tanggal awal mengikuti reservasi. Ketuk tanggal yang tampil untuk memilih hari lain.
- Dari **Admin → Praktik → Tutup interval dokter**, pilih tanggal, ketik jam penutupan WIB, isi alasan, lalu periksa reservasi terdampak. Perubahan daftar sebelum disimpan memerlukan konfirmasi ulang. Kunjungan yang sedang berlangsung terlihat di pratinjau dan tetap aktif. Penutupan berlaku satu kali.
- Setelah pembatalan, reservasi berakhir. Detail menyimpan informasi kunjungan dan alasan pembatalan klinik. Pasien dapat membuat reservasi baru dari katalog.
- Lonceng di Beranda menampilkan jumlah belum dibaca. Admin juga memiliki kotak masuk. Saat aplikasi terbuka, Supabase Realtime menampilkan pemberitahuan yang relevan kepada pasien atau admin. Notifikasi yang terlewat disinkronkan kembali jika koneksi terputus atau aplikasi kembali aktif. Pesan yang dikirim ketika aplikasi tertutup tetap berada di kotak masuk. Push Android dan email memakai pengirim yang dikonfigurasi terpisah. Chrome mendukung banner selama aplikasi terbuka.
- **Ingatkan sehari sebelum kunjungan** di kotak masuk merupakan pilihan pasien. Pengingat eksternal membutuhkan worker terjadwal. Preferensi tampilan kartu Beranda tetap di halaman Akun.

## Persetujuan perubahan jadwal

Pasang `supabase/migrations/20261126125953_visit_proposal_consent.sql` setelah migrasi `visit_changes`. Gunakan versi Flutter yang memuat tombol **Ajukan perubahan jadwal**.

1. Admin membuka detail reservasi, memilih jam praktik yang tersedia, dapat mengisi alasan, lalu menekan **Kirim usulan**. Reservasi lama tetap berlaku. Satu reservasi hanya punya satu usulan yang menunggu. Usulan baru menggantikan yang sebelumnya.
2. Pasien membuka **Lihat detail** dari kartu di atas layar atau memilih pesan pada ikon lonceng. Detail menampilkan kedua jadwal dan batas jawaban. Pasien dapat menyetujui atau menolak.
3. Jam usulan tetap tersedia untuk pemesanan lain. Saat disetujui, server mengecek ulang bentrok. Jika slot masih tersedia, waktu diperbarui tanpa mengganti kode booking atau deposit. Jika slot sudah terisi, jadwal awal tetap berlaku. Usulan kedaluwarsa saat jadwal lama atau jadwal usulan mulai, mana yang lebih awal.
4. Admin dapat melihat hasil jawaban di detail kunjungan. Gunakan **Tutup interval dokter** ketika dokter berhalangan agar jam terdampak tertutup bagi semua pasien.

## Push Android dan email

1. Daftarkan aplikasi Android Firebase dengan package **com.example.untitled1**, unduh file konfigurasi klien `google-services.json` ke `android/app/`, lalu build ulang. Gunakan perangkat atau emulator yang menyediakan Google Play Services. Firebase Cloud Messaging API (HTTP v1) harus aktif. Di DentEasy masuk sebagai pasien, buka lonceng dan tekan **Aktifkan notifikasi Android**. Sistem operasi dapat meminta izin. Push Android memerlukan jaringan, perangkat terdaftar, dan worker. Android yang di-force stop perlu dibuka kembali.
2. Sediakan service account pengirim dengan izin FCM pada proyek yang sama. Simpan JSON-nya sebagai secret Edge Functions `FCM_SERVICE_ACCOUNT`. Simpan rahasia acak berentropi tinggi sebagai `VISIT_WORKER_SECRET`; simpan salinan untuk penjadwal di Supabase Vault. `SUPABASE_URL` dan `SUPABASE_SERVICE_ROLE_KEY` tersedia di lingkungan Edge Functions standar. File kredensial service account selalu berada di luar aplikasi dan Git.
3. Email opsional menggunakan domain pengirim terverifikasi di Resend. Set `RESEND_API_KEY` dan `VISIT_FROM_EMAIL` pada Edge Functions. Worker hanya memproses kanal yang pengirimnya sudah tersedia. Email berisi ajakan membuka DentEasy. Rincian kunjungan ada di aplikasi. Satu pasien bisa memiliki beberapa perangkat.
4. Deploy `supabase functions deploy visit-delivery --no-verify-jwt --project-ref <ref-proyek-uji>` setelah target disetujui. Endpoint ini memverifikasi header `x-worker-secret` sebelum mengakses database. Gunakan Supabase Cron setiap lima menit, metode POST ke `https://<ref-proyek-uji>.supabase.co/functions/v1/visit-delivery`, dengan header `x-worker-secret` yang dibaca dari Vault. Contoh SQL job setelah `pg_cron`, `pg_net` dan Vault aktif, dengan secret Vault bernama `visit_worker_secret` dan `visit_worker_url` (URL fungsi lengkap):

```sql
select cron.schedule('denteasy-visit-delivery','*/5 * * * *',$job$
  select net.http_post(
    url := (select decrypted_secret from vault.decrypted_secrets where name='visit_worker_url'),
    headers := jsonb_build_object('Content-Type','application/json','x-worker-secret',
      (select decrypted_secret from vault.decrypted_secrets where name='visit_worker_secret')),
    body := '{}'::jsonb, timeout_milliseconds := 60000);
$job$);
```

Untuk push Android yang baru, migrasi pengiriman langsung meminta pekerja memproses antrean setelah transaksi selesai. Simpan URL HTTPS lengkap fungsi visit-delivery di Vault sebagai visit_worker_url untuk mengaktifkannya. Cron tetap memproses pengingat dan pengiriman ulang.

Worker menyimpan antrean terpisah per kejadian, kanal dan tujuan. Percobaan kirim menggunakan lease dan retry terbatas. Layar kunci memuat pesan umum. Membuka pesan memerlukan sesi pemilik. Setelah pengguna menolak izin, lonceng dan riwayat tetap tersedia. Pengiriman oleh penyedia eksternal bersifat best effort. Saat penyedia sudah menerima pesan namun respons jaringan hilang, pengiriman ulang mungkin terjadi. Inbox memakai ID kejadian unik.

## Push Android admin

Migrasi `20261129090000_admin_visit_push.sql` mengikuti `dispatch_visit_push_immediately` dan sudah diterapkan di proyek Supabase bersama atas persetujuan pemilik (versi tercatat di server `20261129164850`). Edge Function `visit-delivery` tidak berubah sehingga tidak perlu deploy ulang. Penerimaan push admin di HP masih perlu diuji.

- Admin mengaktifkan **Notifikasi push Android** dari lonceng. Pilihan disimpan per akun di perangkat, sehingga login ulang akun yang sama mendaftarkan perangkat kembali. Logout melepas token.
- Push dikirim untuk reservasi baru, pembatalan oleh pasien, persetujuan atau penolakan usulan (termasuk persetujuan yang gagal karena jam sudah terisi), dan ubah jadwal mandiri. Tindakan klinik dan pengingat tidak dikirim ke admin. Admin tidak menerima email.
- Satu token perangkat hanya dimiliki satu akun. Hak admin diperiksa saat antrean dibuat dan saat akan dikirim.
- Ketukan membuka detail kunjungan, atau kotak masuk admin bila detail tidak dapat diakses. Saat aplikasi di latar depan, pemberitahuan tampil sebagai banner di dalam aplikasi.

Uji di HP setelah migrasi diterapkan: aktifkan dan tolak izin, lalu lakukan kelima tindakan pasien dari perangkat atau browser lain ketika aplikasi admin terbuka, di latar belakang, dan ditutup. Ulangi sesudah logout, login kembali, serta bergantian akun pasien dan admin pada HP yang sama.

## Demo dan pemeriksaan

1. Jalankan pasien di Chrome dan admin pada profil browser lain atau emulator. Gunakan akun fiktif berbeda. Siapkan reservasi dengan jarak di atas dua jam, lalu pindahkan dari pasien. Cocokkan kode, layanan, harga, deposit, dan jam baru di kedua halaman (gunakan Muat ulang pada agenda admin).
2. Batalkan dari admin dengan alasan atau tutup interval yang menyentuh sebagian durasi. Biarkan aplikasi pasien tetap terbuka. Tunggu satu siklus pembaruan, tekan **Lihat**, periksa alasan, dan pastikan detail pembatalan hanya menampilkan riwayat. Buka kotak masuk pada akun pasien lain untuk memeriksa pemisahan data.
3. Dengan Firebase dan worker aktif, kirim perubahan dari admin ketika Android berada di latar belakang. Ketuk pemberitahuan, ulangi setelah menutup aplikasi secara normal, tolak izin dan periksa kembali inbox. Ulangi peralihan akun di perangkat yang sama. Pakai penerima demo yang telah menyetujui pengujian email.
4. Uji Google dengan satu akun admin lama, satu pasien lama dan satu pasien baru pada Android serta Chrome. Cek batal pada pemilih akun, login ulang, UID, formulir telepon, pemulihan sesi serta logout. Uji pengingat dengan data lokal atau jadwal uji terkendali.
5. Jalankan `flutter test integration_test/kunjungan_test.dart -d ID_EMULATOR` untuk skenario antarmuka dengan data simulasi. Skenario ini menguji penyelesaian profil, tautan WhatsApp, pemindahan dan kotak masuk.
6. Jalankan `flutter analyze`, `flutter test`, `flutter build web --debug`, dan `flutter build apk --debug`. Untuk pengujian backend gunakan PostgreSQL kosong dengan btree_gist. Modul Node `tool/test_visit_changes.cjs` menerima (kelas Client dari paket pg, konfigurasi koneksi ke cluster kosong, path absolut folder supabase). Modul membuat role uji dan menolak database yang sudah memiliki skema auth. Gunakan cluster sementara yang dapat dibuang.

Flutter memakai Supabase Data API untuk profil, katalog, reservasi dan notifikasi. Google menyediakan identitas OAuth. Edge Function memakai FCM HTTP v1 untuk push serta Resend API untuk email jika diaktifkan. Bantuan membuka tautan WhatsApp click-to-chat melalui url_launcher.

## Bukti pengujian lokal 26 November 2026

- Seluruh 23 tes Flutter lulus. Enam skenario fitur baru juga dijalankan di Chrome dan emulator Android dengan data fiktif. Pemeriksaan Dart selesai tanpa temuan.
- PostgreSQL sementara menguji dua koneksi yang benar-benar saling menunggu. Pengujian mencakup pemesanan berebut slot, pemindahan versus checkout, penutupan dokter versus checkout, percobaan ulang, audit harga/deposit, penolakan versi lama, kunjungan berlangsung, Tidak hadir, dan isolasi kotak masuk antar pasien.
- Worker diuji dengan transport lokal untuk FCM dan Resend, termasuk token kedaluwarsa dan respons pembatasan laju. Tim dapat mengulangnya dengan `deno run --allow-env tool/test_visit_delivery.ts`. Tes memasang transport simulasi sebelum memanggil worker.
- Google pada layar pelengkapan profil memakai sesi simulasi. Pemilihan akun Google nyata, kecocokan UID akun lama, penerimaan push di latar belakang dan pengiriman email nyata perlu diuji pada proyek uji yang dikonfigurasi. Database Supabase bersama tidak dipakai dalam pengujian ini.

## Kalender dan kotak masuk dua arah

Migrasi 20261126145515_visit_schedule_inbox.sql mengikuti visit_proposal_consent. Setiap kejadian jadwal baru menyimpan pesan untuk pasien dan admin dalam transaksi reservasi. Pesan tindakan sendiri langsung ditandai dibaca. Usulan dari klinik tetap membutuhkan jawaban pasien dan ketersediaan jam diperiksa kembali saat disetujui.

Uji dengan akun pasien pada HP dan admin di Chrome. Buka detail reservasi yang sama. Ajukan perubahan dari admin, lalu setujui dari HP. Periksa waktu lama dan terbaru pada kedua detail. Batalkan reservasi uji lain dari pasien dan periksa lonceng admin tanpa memuat ulang.

Validasi lokal mencakup 29 tes Flutter, 12 skenario Chrome dan pengujian PostgreSQL dengan koneksi bersamaan. Alur kalender admin juga dijalankan pada HP Android 22021211RG dengan data simulasi. Pengiriman antarperangkat melalui akun asli perlu diuji terpisah.


## Pemeriksaan untuk pengumpulan UAS

**Verifikasi 28 November 2026 pada commit `723eea7`.** Analisis Flutter bersih. Seluruh 31 tes lulus di Flutter dan di Chrome. APK debug Android arm64 lolos verifikasi tanda tangan dan build web rilis berhasil. Uji PostgreSQL dengan data fiktif lulus untuk bentrok jadwal, batas satu kali ubah jadwal mandiri, persetujuan klinik, pembatalan dan isolasi akun.

Di Supabase tim, Data API, Realtime, penyimpanan foto, aturan jatah dan pengirim push aktif. Pemeriksaan dengan peran pasien dan admin memastikan pasien lain tidak bisa membaca reservasi atau pesan pasien yang diuji. Pada lima pengiriman setelah push langsung diaktifkan, waktu dari pencatatan kejadian hingga keberhasilan pengiriman dicatat server berkisar 0,46–1,58 detik. Uji di HP mengonfirmasi penerimaan push dan pembukaan detail reservasi. Pengiriman email nyata berada di luar cakupan verifikasi ini.

Alur pasien dan admin diuji memakai data fiktif. Tes Flutter mencakup checkout langsung dan keranjang, pemilihan slot, pembatalan, persetujuan pemindahan, agenda, status Tidak hadir, foto katalog, pemisahan akun dan notifikasi di dalam aplikasi. Tes PostgreSQL menjalankan transaksi bersamaan pada database lokal untuk memeriksa perebutan slot, penutupan interval, percobaan ulang dan penerima notifikasi.

Untuk mengulang pemeriksaan utama, jalankan `flutter analyze` dan `flutter test`. Untuk Chrome gunakan `flutter test --platform chrome`. Bila runner Flutter di Windows memberi HTTP 404 untuk `/canvaskit/chromium/`, salin sementara `canvaskit.js` dan `canvaskit.wasm` dari `bin/cache/flutter_web_sdk/canvaskit/chromium/` milik SDK ke `test/canvaskit/chromium/` selama tes. Kedua file itu hanya diperlukan oleh runner yang mengalami masalah tersebut.

APK demo untuk HP Android arm64 dapat dibangun dengan `flutter build apk --debug --target-platform android-arm64 --dart-define-from-file=config/supabase.local.json`. Hasilnya ada di `build/app/outputs/flutter-apk/app-debug.apk`. Untuk demo Chrome, lihat perintah di bagian pemasangan. Notifikasi di dalam aplikasi bisa diperagakan dengan dua akun yang sedang masuk. Push saat Android ditutup memerlukan konfigurasi Firebase perangkat dan pengujian pengiriman tersendiri.
