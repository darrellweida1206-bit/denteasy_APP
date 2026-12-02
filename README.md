# DentEasy

Aplikasi reservasi klinik gigi. Pasien memilih perawatan, dokter, dan jam kunjungan dari HP. Klinik mengelola jadwal dan reservasi lewat akun admin. Dibuat dengan Flutter dan Supabase untuk UAS Mobile Programming.

## Coba aplikasi di Android

Aplikasi ini untuk HP Android. Tidak perlu memasang Flutter, menjalankan SQL, atau mengisi pengaturan apa pun, karena aplikasi sudah terhubung ke database tim.

1. Buka halaman [Releases](https://github.com/darrellweida1206-bit/denteasy_APP/releases/tag/v1.0) di GitHub ini, lalu unduh file `denteasy.apk` dari rilis terbaru.
2. Buka file yang sudah diunduh di HP, lalu ketuk **Pasang**.
3. Jika Android menolak, buka **Pengaturan** dan izinkan **Pasang dari sumber ini** untuk aplikasi yang Anda pakai mengunduh (misalnya Chrome), lalu ulangi langkah 2.
4. Jika muncul peringatan Play Protect, pilih **Tetap pasang**. Peringatan ini muncul karena aplikasi tidak dipasang lewat Play Store.
5. Buka **DentEasy**, ketuk **Daftar**, lalu isi nama, nomor telepon, email, dan kata sandi. Atau langsung masuk dengan akun Google.

Syarat: HP Android dan koneksi internet. Aplikasi ini belum tersedia untuk iPhone.

**Mencoba sebagai admin:** akun admin tidak dicantumkan di sini. Hubungi pengembang (Darrell Wihardi) untuk mendapatkannya.

## Fitur untuk pasien

- **Daftar dan masuk** dengan email atau akun Google.
- **Katalog layanan** dengan kolom cari. Tiap layanan punya foto, harga, dan durasi.
- **Detail layanan** dengan add-on opsional, misalnya anestesi lokal. Total harga langsung dihitung.
- **Keranjang** untuk menyimpan beberapa layanan, memilih sebagian, mengedit add-on, atau menghapus.
- **Reservasi langsung** tanpa lewat keranjang.
- **Pilih jadwal.** Pilih dokter yang bisa menangani layananmu, tanggal, lalu jam yang masih kosong. Jam yang penuh atau sudah lewat tidak bisa dipilih.
- **Pembayaran simulasi.** Deposit 30 persen lewat BCA, GoPay, atau QRIS. Tidak ada uang sungguhan yang dikirim.
- **Riwayat reservasi** yang dibagi menjadi Mendatang dan Riwayat, lengkap dengan kode booking.
- **Batal atau ubah jadwal.** Pembatalan bisa dilakukan sampai 2 jam sebelum kunjungan. Ubah jadwal mandiri bisa satu kali per reservasi.
- **Usulan jadwal dari klinik.** Jika klinik mengusulkan jam baru, pasien bisa setuju atau menolak.
- **Notifikasi dan pengingat** kunjungan, termasuk pengingat di Beranda.
- **Bantuan.** Tombol untuk menghubungi klinik lewat WhatsApp.

## Fitur untuk admin

- **Jadwal kunjungan** dalam agenda tujuh hari, lengkap dengan jumlah janji per hari dan ringkasan status.
- **Reservasi.** Cari lewat kode booking atau nama pasien, saring menurut dokter, status, dan tanggal, serta lihat riwayat tiap pasien.
- **Tindakan:** batalkan dengan alasan, tandai selesai, atau tandai pasien tidak hadir.
- **Ajukan perubahan jadwal** ke pasien, yang baru berlaku setelah pasien setuju.
- **Katalog:** atur layanan, add-on, harga, durasi, dan foto, termasuk foto layar awal dan layar masuk.
- **Praktik:** atur layanan tiap dokter dan jam praktik mingguan, serta tutup interval tertentu. Reservasi yang terdampak ditampilkan dulu sebelum dibatalkan.
- **Notifikasi push Android** saat ada reservasi baru atau tindakan pasien.

## Aturan penting

- Satu kunjungan ditangani satu dokter untuk semua layanan yang dipilih.
- Jam mulai tersedia setiap 15 menit, dan lama kunjungan mengikuti total durasi layanan.
- Reservasi langsung terkonfirmasi setelah pembayaran simulasi berhasil.

## Teknologi

Flutter untuk aplikasinya, Supabase untuk database, login, dan data langsung (realtime), serta Firebase Cloud Messaging untuk notifikasi push.

## Lanjutan

Membuat proyek Supabase sendiri, urutan SQL, mengaktifkan admin pertama, dan pengujian perubahan jadwal ada di [panduan lengkap](docs/panduan_lengkap.md) dan [revisi kunjungan](docs/revisi_kunjungan.md).
