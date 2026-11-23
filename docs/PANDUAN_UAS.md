# Panduan presentasi DentEasy

## Demo utama

Siapkan proyek sesuai [README](../README.md), dua akun pasien fiktif A dan B, satu akun administrator, serta satu tanggal praktik mendatang dengan slot kosong. Untuk uji serentak, buka A dan B pada dua perangkat atau emulator yang terhubung ke proyek yang sama. Gunakan waktu klinik WIB. Semua dokter pada seed dapat menangani kelima layanan dan durasi add-on sudah termasuk dalam estimasi layanan.

| Langkah | Aksi presenter | Bukti yang ditunjukkan |
| --- | --- | --- |
| 1. Daftar dan masuk | Tekan **Mulai Sekarang**, isi nama, telepon wajib, email dan kata sandi. Jika perlu, konfirmasi email. Coba form masuk kosong dan kata sandi salah, lalu masuk sebagai A. | Pesan validasi, Beranda, empat tab dan tab aktif. Di **Akun**, edit nama dan telepon, lalu tekan **Simpan profil**. |
| 2. Katalog dari internet | Cari **Scaling**, hapus pencarian, lalu tambahkan **Tambal Gigi** ke keranjang. Dari akun administrator, ubah sementara deskripsi Scaling di Katalog, tarik Beranda ke bawah, buka Detail, lalu pulihkan deskripsi aslinya dan muat ulang. | Hasil pencarian menyempit. Detail mengikuti deskripsi pada server. Badge keranjang menunjukkan satu layanan. |
| 3. Pesan langsung | Di Detail Scaling, centang **Anestesi lokal**, lalu **Reservasi langsung**. Pilih dokter, tanggal dan jam. Buka ringkasan, pilih **QRIS**, lalu konfirmasi pembayaran simulasi. | Scaling Rp350.000 + anestesi Rp100.000 = **Rp450.000** untuk 45 menit. Deposit **Rp135.000**, sisa **Rp315.000**. Catat kode booking A1. Tekan Back dari bukti dan periksa Tambal Gigi masih di keranjang. |
| 4. Edit dan simpan keranjang | Tambahkan Scaling dengan anestesi ke keranjang. Simpan lagi layanan yang sama. Dari Keranjang, ganti anestesi dengan Fluoride dan kembalikan ke anestesi. Coba hapus Tambal Gigi dan tambahkan lagi. | Scaling muncul satu kali. Dengan dua layanan, totalnya Rp920.000 saat memakai Fluoride dan Rp900.000 saat memakai anestesi. Durasi keduanya **105 menit**. |
| 5. Buktikan persistensi | Hentikan paksa DentEasy lewat pengaturan aplikasi Android, lalu buka lewat ikon. Login juga sebagai A di perangkat kedua bila tersedia. | Sesi pada perangkat pertama pulih. Kedua layanan, perubahan profil dan reservasi A1 dapat dibaca kembali. Untuk bukti, cocokkan kode A1 dengan Table Editor. |
| 6. Pesan dari keranjang | Centang kedua layanan lalu pilih **Keranjang → Pilih Jadwal**. Pilih satu dokter dan slot lain yang muat 105 menit, misalnya 13.00–14.45. Konfirmasi dengan GoPay. | Total **Rp900.000**, deposit **Rp270.000**, sisa **Rp630.000**. Kode A2 berbeda dari A1. Dua layanan tercatat pada satu reservasi dan item yang dipesan terhapus dari keranjang. |
| 7. Riwayat dan pengingat | Buka **Reservasi**, ketuk A1, lalu cocokkan rincian dengan bukti. Matikan dan aktifkan **Tampilkan pengingat reservasi di Beranda** saat masih ada reservasi mendatang. | Saat aktif, Beranda menampilkan jadwal terdekat. Saat dimatikan, kartu hilang dan kedua kode tetap dapat dibuka di tab Reservasi. |
| 8. Pembatalan dan dua akun | Untuk A1 yang masih minimal dua jam sebelum mulai, tekan **Batalkan reservasi**, coba **Pertahankan**, lalu ulangi dan pilih **Ya, batalkan**. Keluar dari akun A dan masuk sebagai B. Cek jadwal dokter, tanggal dan durasi A1. Buka kembali akun A setelah pemeriksaan. | A1 berpindah ke Riwayat dengan status **Dibatalkan**. Slot tersedia kembali jika belum diambil pasien lain. Pada B, keranjang, profil dan riwayat hanya menampilkan data B. A tetap dapat melihat A1 dan A2. |
| 9. Intent Android | Dari **Akun → Bantuan**, ketuk **Peta referensi**. | Maps atau browser membuka pencarian “klinik gigi”. Tombol kembali Android membawa pasien ke DentEasy. Lokasi merupakan contoh untuk demo. |

### Uji bentrok dan kegagalan

- **Durasi dan jam praktik.** Pada tanggal lain dengan jadwal kosong, A pesan Pemutihan Gigi selama 90 menit mulai 09.00. Saat B memilih dokter yang sama, 10.00 bertumpang tindih dengan kunjungan sampai 10.30. Untuk layanan 90 menit, 11.00 melewati awal istirahat dan 16.00 melewati akhir praktik. Periksa Minggu, jam yang sudah lewat dan batas 30 hari. Hari tanpa jam praktik dokter tersebut menampilkan jadwal kosong. Jam yang sudah lewat tidak ditawarkan.
- **Dua konfirmasi bersamaan.** Pada slot kosong lain, siapkan dua pasien pada layar pembayaran untuk dokter dan jam yang sama. Gunakan jalur keranjang untuk keduanya, lalu konfirmasi hampir bersamaan. Satu pasien mendapat kode. Pasien lainnya mendapat pilihan jadwal lain dan masih memiliki isi keranjangnya. Cocokkan jumlah reservasi dan pembayaran untuk slot itu di database.
- **Ketuk ulang, Back dan retry.** Ketuk konfirmasi dua kali dengan cepat. Setelah bukti tampil, tekan Back dan periksa hanya ada satu kode dan satu deposit. Untuk menguji kegagalan koneksi, matikan jaringan setelah memilih metode, konfirmasi, lalu sambungkan kembali dan tekan **Coba lagi** di layar yang sama. Periksa kode dan jumlah baris pembayaran. Jika harga atau durasi berubah setelah ringkasan dibuka, aplikasi meminta pasien memuat ulang layanan dan menyetujui estimasi baru.
- **Kunjungan lampau.** Pada akun demo yang memiliki reservasi dengan waktu selesai yang sudah berlalu, buka detail. Statusnya **Jadwal telah berlalu** dan tombol pembatalan tidak tersedia. Reservasi yang baru mulai berstatus **Jadwal sedang berlangsung**.

### Demo admin dan checkout sebagian

- Masuk memakai email petugas yang sudah diaktifkan. Buka **Praktik**, pilih dokter dan periksa layanan serta interval praktiknya. Perubahan yang mengganggu reservasi aktif ditolak dengan kode booking.
- Di **Katalog**, ubah add-on untuk satu layanan. Pada akun pasien, buka ulang detail layanan itu dan periksa pilihannya.
- Di keranjang dengan tiga layanan, pilih dua. Periksa total dan durasi di ringkasan. Sesudah konfirmasi, layanan ketiga tetap tersimpan.
- Di **Reservasi** admin, cari kode booking. Batalkan kunjungan mendatang dengan alasan, lalu muat ulang detail di sisi pasien untuk melihat alasannya. Kunjungan terkonfirmasi yang sudah berakhir dapat ditandai selesai.

## Matriks rubrik UAS

| Nama kriteria | Halaman / widget yang ditunjukkan | File / fungsi yang dibuka |
| --- | --- | --- |
| Widgets dan layout | Beranda memakai `Scaffold`, `AppBar`, `SafeArea`, `ListView`, serta `Row`, `Expanded` dan `Column` untuk kartu layanan. | [home_page.dart](../lib/home_page.dart) · `build`, `kartuLayanan` |
| Activity dan navigasi | Android membuka `MainActivity`. Tab aktif mengikuti pilihan pasien. Mengetuk layanan membuka Detail melalui `Navigator` dan `MaterialPageRoute`. | [MainActivity.kt](../android/app/src/main/kotlin/com/example/untitled1/MainActivity.kt) · [Manifest launcher](../android/app/src/main/AndroidManifest.xml) · [main_navigation.dart](../lib/main_navigation.dart) · `gantiTab` · [home_page.dart](../lib/home_page.dart) · `bukaDetail` |
| Intent eksternal | Bantuan membuka pencarian di Maps/browser melalui Android `ACTION_VIEW`. | [bantuan_page.dart](../lib/bantuan_page.dart) · `bukaPeta`, `launchUrl` |
| Gestures | Di form Masuk, ketuk ruang kosong untuk menutup keyboard dengan `GestureDetector`. Ketuk kartu layanan, gulir daftar, tarik untuk menyegarkan katalog. | [login_page.dart](../lib/login_page.dart) · `build` · [home_page.dart](../lib/home_page.dart) · `kartuLayanan`, `muatUlangBeranda` |
| Button dan TextView | Tombol **Mulai Sekarang** (`ElevatedButton`), konfirmasi (`FilledButton`) dan teks total/deposit (`Text`). | [splash_page.dart](../lib/splash_page.dart) · `build` · [pembayaran_page.dart](../lib/pembayaran_page.dart) · `konfirmasi`, `KonfirmasiPage` |
| EditText dan validasi | `TextFormField` untuk identitas dan kata sandi, `TextField` untuk pencarian layanan. | [register_page.dart](../lib/register_page.dart) · `daftar` · [login_page.dart](../lib/login_page.dart) · `masuk` · [form_pasien.dart](../lib/form_pasien.dart) · `validasiEmail` |
| Checkbox | Setiap `CheckboxListTile` mewakili satu ID add-on. Pilihan mengubah estimasi dan dapat diedit di Keranjang. | [detail_page.dart](../lib/detail_page.dart) · `loadPilihan`, `simpanKeKeranjang` |
| Spinner dan picker | Jadwal memakai `DropdownButtonFormField` untuk satu dokter, `showDatePicker` untuk tanggal dan `ChoiceChip` untuk jam WIB. | [jadwal_page.dart](../lib/jadwal_page.dart) · `pilihTanggal`, `loadJadwal`, `lanjut` |
| Radio | `RadioGroup` dan `RadioListTile` memilih satu metode simulasi BCA, GoPay, atau QRIS. | [pembayaran_page.dart](../lib/pembayaran_page.dart) · `build`, `konfirmasi` |
| Toggle | `Switch` menyimpan preferensi di Akun. Beranda membaca preferensi sebelum menampilkan kunjungan terdekat. | [profile_page.dart](../lib/profile_page.dart) · `simpanProfil` · [supabase_service.dart](../lib/supabase_service.dart) · `loadPengingat` |
| Input events dan views | `onChanged` menyaring katalog dengan `setState`, `onTap` membuka detail riwayat, `onPressed` memicu dialog pembatalan. | [home_page.dart](../lib/home_page.dart) · `build` · [riwayat_page.dart](../lib/riwayat_page.dart) · `bukaDetail` · [detail_reservasi_page.dart](../lib/detail_reservasi_page.dart) · `konfirmasiPembatalan` |
| API melalui internet | Katalog dibaca dengan `.select()`. Jadwal dan konfirmasi dipanggil melalui `.rpc()` menggunakan sesi pasien. | [supabase_service.dart](../lib/supabase_service.dart) · `loadLayanan`, `loadJadwal`, `buatReservasi` · [data.dart](../lib/data.dart) · `Layanan.fromJson` |
| Data persistence | Buka ulang aplikasi dan cocokkan profil, keranjang dan kode booking. RLS membatasi data menurut akun. | [main.dart](../lib/main.dart) · `initState` · [supabase_service.dart](../lib/supabase_service.dart) · `loadKeranjang`, `loadRiwayat` · [schema.sql](../supabase/schema.sql) · kebijakan RLS |
| Proses bisnis lengkap | Ringkasan → pembayaran simulasi → kode booking → detail → pembatalan. Database menghitung harga dan menolak waktu bertumpang tindih. | [ringkasan_page.dart](../lib/ringkasan_page.dart) · `lanjut` · [schema.sql](../supabase/schema.sql) · `create_reservation`, `cancel_reservation` |

## Menjelaskan aliran data kepada dosen

**Dari layar ke data.** Saat pasien masuk, Supabase Auth memberi sesi. Flutter memakainya untuk meminta layanan aktif lewat Data API. SDK mengembalikan daftar data, lalu `Layanan.fromJson` mengubah setiap baris menjadi objek Dart. Beranda menunggu hasil dengan `await` dan memperbarui tampilan dengan `setState`. Pencarian menyaring nama dari daftar yang sudah dimuat. [Kode katalog](../lib/home_page.dart) · [Query dan model](../lib/supabase_service.dart)

**Mengapa memakai fungsi SQL untuk checkout?** Satu ketukan harus menyimpan beberapa baris yang saling berkaitan. Flutter mengirim ID pilihan, waktu, metode dan estimasi yang disetujui. Fungsi `create_reservation` mengenali pasien lewat `auth.uid()`, memeriksa slot, menghitung kembali harga/durasi dan menyimpan satu transaksi. Jika ada bentrok atau total berubah, PostgreSQL membatalkan seluruh perubahan. Retry pada layar yang sama memakai ID permintaan yang sama. Riwayat membaca salinan nama dan harga saat dipesan agar bukti lama tetap sesuai dengan transaksi awal. [Pemanggilan Dart](../lib/supabase_service.dart) · [Fungsi SQL](../supabase/schema.sql)

| Contoh kelas | Penerapan di DentEasy |
| --- | --- |
| Pada MusicPlayer, `http.get` mengirim permintaan ke URL dan `jsonDecode` membaca isi respons. | SDK `supabase_flutter` menyusun permintaan HTTPS, menyertakan sesi dan membaca JSON. Pola Dart tetap memakai `Future`, `await`, model `fromJson`, loading dan penanganan error. |
| Pada contoh SQLite, `openDatabase` membuka file di perangkat, lalu `db.query` dan `db.insert` membaca atau menulis tabel di sana. | DentEasy menyimpan tabel di PostgreSQL pada Supabase. Dua perangkat yang login dengan akun pasien yang sama membaca data yang sama melalui internet. SDK memulihkan sesi saat aplikasi dibuka kembali. |

**Bukti saat demo.** Buka Table Editor pada proyek demo, cari A1 di `reservations.booking_code`, lalu gunakan `reservations.id` untuk mencocokkan `reservation_items.reservation_id` dan `payments.reservation_id`. Untuk A1 ada satu pembayaran dengan `amount = 135000` dan `is_simulated = true`. Setelah pembatalan, kode yang sama berstatus `cancelled`. Jika log Data API tersedia, cocokkan waktu konfirmasi dengan panggilan `/rest/v1/rpc/create_reservation`. Saat menunjukkan layar, tampilkan hanya data pasien fiktif.

## Hasil verifikasi

| Lingkungan | Yang sudah diperiksa |
| --- | --- |
| Flutter lokal setelah penambahan admin | Analisis kode dan delapan pengujian widget, termasuk navigasi petugas dan pemilihan dua dari tiga layanan dalam keranjang. Kedua alur berjalan dari formulir pendaftaran dan login, melalui pemilihan layanan, hingga kode booking muncul kembali di riwayat dan bisa dibatalkan. Respons Auth dan Data API disimulasikan. Pengujian juga mencakup form salah/kosong, edit profil, pemisahan akun, pengingat, bentrok, retry dan navigasi kembali. [Tes alur checkout](../test/checkout_test.dart) · [Tes akun dan keranjang](../test/widget_test.dart) · [Tes riwayat](../test/reservasi_test.dart) |
| PostgreSQL lokal setelah migrasi | Skema, seed dan migrasi dijalankan dengan dua identitas uji. Pemberian dan pencabutan akses admin, pembatalan dua jam, pemesanan mendadak, alasan pembatalan, status selesai, kecocokan layanan, validasi telepon dan perubahan jadwal dokter diperiksa. Dua transaksi yang berebut slot menghasilkan satu reservasi dan satu deposit. Untuk Scaling dengan anestesi, database mencatat deposit Rp135.000 dan sisa Rp315.000. Uji juga mencakup kode unik, retry, pembatalan dan pelepasan slot, batas tanggal, kunjungan 90 menit, serta checkout beberapa layanan yang menyisakan item di luar pesanan. |
| Android | Build APK debug. Pada tahap sebelumnya, emulator Android membuka layar awal dan pengujian halaman Bantuan memperlihatkan `ACTION_VIEW` diterima Google Maps. |

**Masih perlu diuji pada Supabase tim.** Setelah pembaruan SQL dipasang, uji kembali alur ini menggunakan akun tim. Ikuti demo di atas pada Android dengan URL/key publik tim untuk memeriksa email konfirmasi sungguhan, permintaan jaringan, pemulihan sesi setelah proses Android dihentikan, data lintas perangkat, dua konfirmasi bersamaan melalui Data API, serta bukti di Table Editor. [Konfigurasi Android Studio dan pemeriksaan koneksi](../README.md)
