# Nyam! Makan

Nyam! Makan adalah aplikasi kuliner berbasis Flutter yang membantu pengguna
menemukan restoran, menjelajahi menu, membaca ulasan, dan membuat reservasi.
Aplikasi ini juga menyediakan fitur untuk pemilik restoran dan administrator.

## Fitur

### Pengguna

- Mencari restoran dan menyaring hasil berdasarkan preferensi.
- Melihat lokasi, informasi, menu, promo, dan ulasan restoran.
- Menyimpan restoran dan menu ke daftar favorit.
- Membuat dan memantau reservasi.
- Melihat notifikasi di dalam aplikasi.
- Bertanya kepada Asisten Nyam! tentang restoran, menu, promo, dan reservasi.

### Pemilik restoran

- Mendaftarkan dan mengelola profil restoran serta menu.
- Mengelola promo dan reservasi yang masuk.
- Mengatur status buka atau tutup restoran.
- Mengajukan layanan Premium & Boost melalui pembayaran QRIS manual dan
  mengunggah bukti pembayaran untuk diperiksa administrator.

### Administrator

- Mengelola pengguna dan pengajuan restoran.
- Menyetujui atau menolak pendaftaran, memberikan alasan, dan meninjau banding.
- Mengatur QRIS Premium serta memeriksa bukti pembayaran dan status Boost.

## Teknologi

- **Flutter / Dart** untuk aplikasi.
- **Firebase Authentication** untuk autentikasi.
- **Cloud Firestore** untuk data aplikasi.
- **Firebase AI Logic (Gemini)** untuk chatbot.
- **Firebase Cloud Messaging (FCM)** untuk push notification.
- **Cloud Functions for Firebase** untuk pemrosesan server Premium & Boost dan
  pengiriman push notification.

## Persyaratan

- Flutter SDK dengan Dart yang memenuhi batasan di `pubspec.yaml` (Dart 3.9.2
  atau lebih baru).
- Node.js 22 jika akan memasang dependensi atau men-deploy Cloud Functions.
- Project Firebase yang sudah dikonfigurasi untuk platform aplikasi yang akan
  dijalankan.

## Menjalankan aplikasi

1. Pastikan konfigurasi Firebase untuk platform tujuan mengarah ke project yang
   benar. Jangan membagikan atau mengunggah private key/service account.
2. Dari root repository, pasang dependensi Flutter:

   ```sh
   flutter pub get
   ```

3. Jalankan aplikasi:

   ```sh
   flutter run
   ```

Untuk menjalankan tes Flutter:

```sh
flutter test
```

## Cloud Functions dan layanan Firebase

Beberapa fitur memerlukan konfigurasi Firebase tambahan:

- Push notification ke perangkat memerlukan FCM, izin notifikasi pada
  perangkat, dan Cloud Function yang sudah di-deploy.
- Premium & Boost memerlukan Cloud Functions di region `asia-southeast2`.
  Pembayaran tetap dilakukan manual melalui QRIS; administrator memeriksa bukti
  pembayaran sebelum Boost diaktifkan.
- Chatbot memerlukan Firebase AI Logic dan akses Firestore sesuai aturan
  keamanan project.

Untuk memasang dependensi dan men-deploy fungsi yang tersedia di repository,
gunakan Firebase CLI dari root project:

```sh
cd functions
npm install
cd ..
firebase deploy --only functions
```

Cloud Functions for Firebase memerlukan paket Blaze dan akun billing. Biaya
bergantung pada pemakaian dan layanan pendukung; lihat
[panduan deployment dan akses admin](functions/README.md) sebelum men-deploy.
Pastikan project Firebase yang dipilih benar. Jangan membuka akses Firestore
untuk semua pengguna demi mengatasi masalah izin.

## Struktur repository

```text
lib/
  models/       Model data aplikasi
  providers/    State management
  screens/      Halaman aplikasi berdasarkan peran
  services/     Integrasi Firebase dan layanan aplikasi
  widgets/      Komponen UI bersama
functions/      Cloud Functions untuk backend
test/           Tes aplikasi
assets/         Gambar dan aset aplikasi
```

## Catatan keamanan

- Jangan menaruh credential server, service account key, atau rahasia API di
  aplikasi Flutter.
- Batasi akses Firestore berdasarkan pengguna dan perannya.
- Sebelum mengaktifkan enforcement App Check, pastikan semua aplikasi yang
  digunakan sudah terdaftar dan permintaannya terverifikasi.
