# Panduan lengkap pengembang

Isi README lama dipindahkan ke sini. Untuk ringkasan aplikasi, lihat [README](../README.md).

# DentEasy · UAS Mobile Programming

Panduan perubahan jadwal, WhatsApp, login Google, notifikasi dan demo tersedia di [Revisi kunjungan](revisi_kunjungan.md).

Aplikasi Flutter untuk demo reservasi klinik gigi. Pasien bisa memesan langsung atau melalui keranjang, memilih satu dokter dan slot WIB, lalu mengonfirmasi deposit simulasi. Supabase menyimpan reservasi, rincian harga dan catatan pembayaran. Pasien dapat membuka riwayat, membatalkan kunjungan mendatang, mengatur pengingat Beranda, dan menghubungi klinik lewat WhatsApp melalui Bantuan.

**Memakai proyek Supabase tim untuk demo UAS?** Langsung ke bagian **2. Jalankan dari Android Studio di Windows**. Skema dasar sudah tersedia di proyek bersama. Untuk pembaruan fitur, cocokkan daftar migrasi di panduan revisi kunjungan.

## Memperbarui proyek yang sudah dipakai

Jika schema dan seed sudah pernah dijalankan, buka **SQL Editor → New query** di proyek Supabase yang sama. Jalankan seluruh [upgrade_admin.sql](../supabase/upgrade_admin.sql) **sekali**, lalu buka kembali aplikasi. Pembaruan berlaku dalam satu transaksi dan mempertahankan akun, keranjang, pembayaran serta riwayat. Pasien lama dengan telepon kosong dapat melengkapinya di **Akun**. Pasangan dokter dan layanan lama dipertahankan pada awal migrasi. Admin dapat menyesuaikannya di **Praktik**.

## Status kunjungan Tidak hadir

Jalankan [upgrade_reservation_no_show.sql](../supabase/upgrade_reservation_no_show.sql) sekali di SQL Editor setelah `upgrade_admin.sql`. Setelah jadwal berakhir, buka detail reservasi terkonfirmasi sebagai admin. Pilih **Tandai selesai** bila kunjungan terlaksana atau **Tandai tidak hadir** bila pasien tidak datang. Sampai hasilnya dicatat, pasien melihat **Jadwal telah berlalu** dan admin bisa menemukan reservasinya melalui **Perlu ditinjau** pada periode agenda yang sesuai.

### Menampilkan jam terisi dan jam yang sudah lewat

Pada proyek Supabase yang sudah menjalankan `upgrade_admin.sql`, jalankan seluruh [upgrade_schedule_display.sql](../supabase/upgrade_schedule_display.sql) di **SQL Editor → New query**. Buka kembali layar **Pilih Jadwal**. Jam yang terisi atau sudah lewat tampil abu-abu dan tidak dapat dipilih. Aplikasi masih bisa menampilkan jam tersedia dengan cara lama selama migrasi tampilan belum dipasang.

### Mengatur foto yang tampil untuk pasien

Jalankan [upgrade_customer_images.sql](../supabase/upgrade_customer_images.sql) di SQL Editor setelah `upgrade_admin.sql`. Masuk sebagai admin, buka **Katalog → Foto layar awal dan login**, lalu pilih foto bawaan atau masukkan URL HTTPS yang langsung menampilkan gambar publik. Ubah gambar layanan lewat **Katalog → Layanan → Edit layanan**. Untuk memilih file lokal, jalankan [upgrade_customer_photo_upload.sql](../supabase/upgrade_customer_photo_upload.sql), lalu gunakan **Pilih file foto**. Pilih JPG, PNG, atau WebP maksimal 5 MB. Setelah melihat pratinjau, simpan perubahan untuk menampilkan gambar di aplikasi pasien. Gunakan foto publik yang memang ditujukan untuk tampilan aplikasi. Pasien melihat foto baru saat membuka ulang layar awal atau login, atau memuat ulang katalog. Untuk Flutter Web, pakai host gambar yang mengizinkan aplikasi membaca gambar melalui CORS.

### Mengaktifkan administrator pertama

1. Daftarkan akun khusus petugas melalui DentEasy dengan nama dan nomor telepon, lalu konfirmasi email bila diminta.
2. Sebagai pemilik proyek, buka **Authentication → Users**, cari email petugas dan salin **User UID** miliknya.
3. Di SQL Editor, ganti teks `GANTI_DENGAN_UID_PETUGAS` dalam perintah berikut dengan UID tersebut dan jalankan satu kali.

   ```sql
   insert into public.clinic_admins (user_id)
   values ('GANTI_DENGAN_UID_PETUGAS'::uuid)
   on conflict (user_id) do nothing;
   ```

4. Keluar dan masuk kembali dengan email petugas melalui tombol **Masuk** yang sama. Akun ini membuka **Jadwal kunjungan**. Siapkan akun pasien terpisah untuk demo. Untuk mencabut akses petugas, pemilik proyek menghapus baris UID tersebut dari `clinic_admins`. Setiap tindakan admin diperiksa di database.

## 1. Siapkan proyek Supabase baru

1. Buat proyek baru di Supabase Dashboard. Simpan password database di tempat pribadi. Tunggu sampai proyek siap.
2. Buka **SQL Editor → New query**. Jalankan [supabase/schema.sql](../supabase/schema.sql), [supabase/seed.sql](../supabase/seed.sql), [upgrade_admin.sql](../supabase/upgrade_admin.sql), [upgrade_schedule_display.sql](../supabase/upgrade_schedule_display.sql), [upgrade_customer_images.sql](../supabase/upgrade_customer_images.sql), [upgrade_customer_photo_upload.sql](../supabase/upgrade_customer_photo_upload.sql), dan [upgrade_reservation_no_show.sql](../supabase/upgrade_reservation_no_show.sql) secara berurutan. Setelah itu, jalankan **semua file** di [supabase/migrations](../supabase/migrations) dari nama terkecil ke terbesar untuk fitur perubahan jadwal dan notifikasi. Jalankan setiap file dalam query terpisah. Seed dapat diulang dan melewati baris yang sudah ada. Bila muncul pesan tabel sudah ada, periksa proyek tujuan dan hasil eksekusi sebelumnya.
3. Buka **Table Editor**. Pada proyek baru seharusnya terlihat 5 baris di `services`, 3 di `doctors`, 3 di `addons` dan 36 di `doctor_schedules`. Profil akan dibuat otomatis saat pengguna dibuat di Auth.
4. Di **Authentication → Sign In / Providers**, aktifkan **Email** dan pendaftaran pengguna. Bila **Confirm email** aktif, pasien harus mengonfirmasi email sebelum login. Untuk demo, siapkan dua akun pasien fiktif. Gunakan alamat uji yang bisa menerima email bila konfirmasi diaktifkan.
5. Pastikan **Data API** aktif dengan skema `public` diekspos. Ambil **Project URL** dan **Publishable key** dari panel **Connect** atau **Settings → API Keys**. Key lama berlabel **anon / public** juga didukung. Gunakan hanya key publik pada konfigurasi Flutter. Simpan secret key, service_role dan password database di luar aplikasi. [Panduan Flutter Supabase](https://supabase.com/docs/guides/getting-started/quickstarts/flutter)

## 2. Jalankan dari Android Studio di Windows

1. Buka folder proyek Flutter **denteasy_mobile** yang berisi `pubspec.yaml`. SDK proyek saat diperiksa adalah Flutter 3.47.1 dan Dart 3.13.1.
2. Dari terminal proyek, jalankan dua perintah berikut. Lewati perintah salin jika file lokal sudah diisi.

   ```powershell
   Copy-Item config/supabase.example.json config/supabase.local.json
   flutter pub get
   ```

3. Isi kedua nilai dalam `config/supabase.local.json` dengan URL HTTPS proyek dan key publiknya. File lokal ini masuk `.gitignore`.
4. Pilih **Run → Edit Configurations**. Buat atau pilih konfigurasi **Flutter** dengan entrypoint `lib/main.dart`, lalu isi **Additional run args** dengan `--dart-define-from-file=config/supabase.local.json`. Jalankan ulang aplikasi setiap kali konfigurasi diubah.
5. Jalankan emulator dari **Tools → Device Manager** atau sambungkan HP dengan USB debugging aktif. Pilih perangkat Android di toolbar dan tekan **Run**. Padanan dari terminal:

   ```powershell
   flutter devices
   flutter run -d ID_PERANGKAT --dart-define-from-file=config/supabase.local.json
   ```

Untuk menjalankan pasien di Chrome dan admin di HP secara bersamaan, buka terminal kedua dan jalankan `flutter run -d chrome --web-port 7357 --dart-define-from-file=config/supabase.local.json`. Masuk dengan akun pasien dan petugas yang berbeda.

Dengan konfigurasi terisi, Flutter menyiapkan SDK. Sesi tersimpan membuka Beranda pasien atau Jadwal kunjungan admin sesuai peran akun. Pengguna baru dapat memilih **Daftar** untuk mendaftar atau **Masuk** untuk memakai akun yang sudah ada. Tanpa konfigurasi yang valid, aplikasi menampilkan petunjuk pengisian.

## 3. Verifikasi koneksi nyata

Dari PowerShell di folder proyek, jalankan:

```powershell
.\tool\cek_koneksi.ps1
```

Masukkan email dan password akun fiktif yang sudah terkonfirmasi saat diminta. Skrip memakai URL dan key yang sama dengan Flutter, login melalui Supabase Auth, lalu memakai sesi pasien untuk membaca katalog melalui Data API. Hasil awal seharusnya menampilkan lima layanan, termasuk **Scaling & Cleaning** seharga **350000** dengan durasi **45** menit. Skrip mengakhiri sesi ujinya. Jika login gagal, periksa status konfirmasi akun dan pasangan URL/key. Jika katalog kosong, periksa eksekusi seed. Respons penolakan akses setelah login perlu diperiksa di grants dan RLS.

Untuk mengulang pemeriksaan lokal, jalankan `flutter analyze`, `flutter test` dan `flutter build apk --debug`. Untuk memasang APK yang terhubung ke proyek tim, bangun dengan `flutter build apk --debug --dart-define-from-file=config/supabase.local.json`.

## 4. Demo dan materi kuliah

1. Masuk sebagai pasien A, tambahkan **Tambal Gigi** ke keranjang. Kembali ke katalog, cari **Scaling**, pilih **Anestesi lokal** dan gunakan **Reservasi langsung**. Pilih satu dokter, tanggal dan jam. Periksa total **Rp450.000**, deposit simulasi **Rp135.000** dan sisa **Rp315.000**. Catat kode booking.
2. Buka **Keranjang** untuk melihat Tambal Gigi yang masih tersimpan. Tambahkan Scaling dengan anestesi ke keranjang dan pesan kedua layanan pada slot lain. Estimasinya **105 menit**. Cocokkan kedua kode booking di tab **Reservasi** dan di Supabase.
3. Pilih sebagian item keranjang untuk memperlihatkan bahwa item lain tetap tersimpan. Buka ulang aplikasi, periksa riwayat, ubah toggle pengingat di **Akun**, lalu batalkan salah satu reservasi yang masih berjarak minimal dua jam. Masuk sebagai pasien B untuk mengecek pemisahan data. Demonstrasikan intent melalui **Akun → Bantuan → Hubungi via WhatsApp**.

4. Masuk sebagai petugas. Di **Katalog**, atur layanan, biaya, durasi dan pasangan add-on. Di **Praktik**, atur layanan setiap dokter serta interval praktik. Di **Reservasi**, cari kode pasien lalu buka detailnya. Admin dapat membatalkan sebelum kunjungan dengan alasan, atau menandai selesai sesudah jam kunjungan berakhir.

Satu kunjungan memakai satu dokter yang menangani seluruh layanan terpilih. Jam mulai ditawarkan setiap 15 menit dari awal interval praktik. Durasi kunjungan mengikuti jumlah menit layanan. Pasien dapat mengambil slot yang masih tersedia meski kurang dari dua jam sebelum mulai. Pembatalan mandiri dibuka hingga dua jam sebelum kunjungan. Reservasi langsung terkonfirmasi setelah checkout simulasi berhasil.

Flutter membaca katalog melalui Data API dan mengubah JSON menjadi objek `Layanan`. Saat pasien mengonfirmasi, satu fungsi PostgreSQL menyimpan kunjungan, rincian harga dan deposit simulasi. Riwayat memakai data tersebut saat pasien masuk kembali. [Kode akses data](../lib/supabase_service.dart) · [Skema dan fungsi SQL](../supabase/schema.sql)

[Panduan demo dan pengujian perubahan jadwal](revisi_kunjungan.md) memuat langkah untuk memperagakan dua akun, persetujuan pasien, penutupan interval dokter dan notifikasi.
