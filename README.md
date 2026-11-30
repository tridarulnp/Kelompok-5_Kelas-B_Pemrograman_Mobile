# Campus Facility — Flutter + backend terintegrasi

Aplikasi aktual berada di `campus_facility_app`, backend di `backend`. Dashboard visual asli dipertahankan; runtime tidak memilih mock repository. Login/registrasi, pemulihan sesi, dashboard, riwayat/pencarian/filter/paginasi, detail/foto privat, pembuatan laporan (0–3 foto), profil, logout, update petugas dan statistik sekarang memanggil backend.

## Backend milik sendiri

Prasyarat Node 22.23.4 + npm. Jalankan dari hasil ekstraksi:

```sh
cd backend
npm ci
cp .env.example .env
npm run migrate
npm run admin
npm test
npm start
```

Windows: gunakan `Copy-Item .env.example .env`. Admin dibuat lewat prompt CLI, bukan melalui registrasi mahasiswa. Tidak ada akun/password default. Lihat [backend/README.md](backend/README.md) dan [API](backend/API.md). Server default port 3000, bind loopback; data SQLite/foto disimpan lokal privat. Tidak ada ketergantungan pada VPS pembuat.

## Flutter

Prasyarat Flutter dengan Dart >=3.9 <4 (verifikasi menggunakan Flutter SDK yang sudah tersedia, bukan SDK disertakan). `pubspec.lock` dan backend `package-lock.json` disertakan.

```sh
cd campus_facility_app
flutter pub get
flutter analyze
flutter test
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000/api/v1/
```

- Android emulator: `10.0.2.2` menunjuk komputer host server, bukan server eksternal. Manifest utama sudah memiliki INTERNET. HTTP cleartext diizinkan hanya manifest debug; release gunakan HTTPS milik operator.
- HP fisik: atur `.env` backend `HOST=0.0.0.0` hanya di LAN tepercaya, buka firewall port 3000 untuk perangkat sendiri, gunakan `--dart-define=API_BASE_URL=http://ALAMAT_LAN_KOMPUTER_SENDIRI:3000/api/v1/` (ganti placeholder). Alternatif USB `adb reverse tcp:3000 tcp:3000` lalu URL `http://127.0.0.1:3000/api/v1/`. Tidak ada alamat/credential server pembuat dalam aplikasi.
- URL wajib diakhiri `/api/v1/`; perubahan dart-define memerlukan rebuild. Default app adalah emulator Android di atas.
- Session memakai `flutter_secure_storage`. iOS memiliki deskripsi izin galeri; native entitlement/signing dan perilaku secure storage/galeri masih harus diuji pada perangkat tujuan. HTTP lokal di iOS memerlukan kebijakan ATS pengembangan sendiri; rilis HTTPS.
- Pilih JPEG/PNG/WebP maksimal 5 MiB per foto; HEIC perlu konversi. Maksimal 3 foto, dapat dihapus sebelum kirim. Timeout kirim: periksa riwayat sebelum mencoba ulang.

## Flutter web (opsional, same-origin)

Backend tidak membuka CORS lintas-origin. Untuk web, buat build dengan URL API HTTPS origin yang sama, sajikan `build/web` dari web server/reverse proxy Anda dan proxy `/api/v1/` ke backend. Jangan menaruh folder data/foto backend dalam root publik. `flutter run -d chrome` pada port berbeda tidak otomatis bekerja tanpa reverse proxy. Secure storage web membutuhkan HTTPS atau localhost; jangan memakai HTTP alamat LAN web. Uji runtime rilis ini memakai Edge headless, origin localhost sama dengan API, backend SQLite/foto sungguhan di direktori sementara.

## Implementasi dan bukti

- Entry `main.dart` → `SessionGate` → auth/dashboard role-bound; `lib/screens.dart` berisi layar terhubung, `lib/data` implementasi HTTP/session/repository.
- Tidak ada Firebase aktif, dummy sukses, atau seed laporan runtime. Data kosong ditampilkan kosong.
- Foto privat diambil dengan header bearer ke origin backend yang dibatasi, lalu dirender dari bytes. Token tidak ditempelkan ke URL.
- Student dibatasi kepemilikan oleh server, bukan hanya menyembunyikan tombol UI. Admin hanya dibuat CLI; role selector login tidak memberi hak admin.
- Error validasi, error API/jaringan, retry, loading dan kegagalan logout ditangani. Tidak ada retry otomatis POST.
- [Verifikasi dan batasan](docs/VERIFICATION.md): analyzer bersih, 6 tes Flutter lulus, web compile dan alur browser nyata lulus, backend dua suite HTTP lulus. **Bukan klaim Android APK/iOS runtime sudah diuji.**

ZIP source tidak membawa `.env`, database, foto pengguna, token, node_modules, cache/build, `.git`, atau kredensial pengujian. Instal dependency pada mesin Anda. Dokumentasi discovery lama hanya konteks kebutuhan, bukan status implementasi terkini.
