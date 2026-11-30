# Verifikasi integrasi — 30 November 2026

## Hasil yang benar-benar dijalankan

- Flutter analyzer pada SDK Windows yang sudah tersedia: `No issues found!`.
- `flutter test`: **6 tes lulus** (4 kontrak HTTP/session + 2 widget binding). Uji token/header, penolakan URL foto eksternal, 401 non-JSON, logout gagal/sukses, login role/persist, error registrasi, dashboard angka API dan navigasi profil. MockClient hanya digunakan dalam tes, bukan runtime.
- `flutter build web --dart-define=API_BASE_URL=http://127.0.0.1:34981/api/v1/`: berhasil, termasuk wasm dry-run. Ini bukan build APK/iOS.
- Build tersebut dijalankan dengan Edge headless Playwright (viewport 430×932), Express dan SQLite/foto sungguhan. Alur lulus: registrasi UI → dashboard kosong nyata → reload/pemulihan sesi → pilih tiga PNG lewat file chooser asli → multipart create → detail → GET foto dengan Authorization dan tanpa token URL → simpan profil/GET ulang → logout → login admin → buka laporan → status Diproses + tanggapan → PATCH + GET ulang menampilkan hasil. Tidak ada pageerror. Log raw teredaksi token: `browser-runtime.log` (URL localhost QA, bukan konfigurasi aplikasi).
- Fresh-extract ZIP pada Windows: `flutter pub get`, `flutter analyze` (No issues found), `flutter test` (6 lulus), dan `flutter build web` berhasil. Log lengkap: `flutter-fresh-extract.log`. Packaging awal sempat mengecualikan lib/data karena filter terlalu luas; sudah diperbaiki, lalu seluruh perintah diulang pada hasil ekstrak yang lengkap.
- Backend `npm test` menjalankan dua suite HTTP nyata pada DB/foto sementara; pengujian mencakup ownership/IDOR, revocation, upload negatif, rollback, statistik, profil dan persistence. Hasil fresh-extract dicatat di `backend-test.log` saat packaging.

## Batasan jujur

Android APK/release dan iOS native belum dibuild/dijalankan; izin galeri, secure storage native, signing/entitlement dan konektivitas perangkat fisik masih perlu UAT perangkat tujuan. Browser bukan bukti native lulus. Statistik UI, filter/paginasi dan semua variasi error belum dijalankan end-to-end browser, meskipun implementasinya terhubung dan kontrak backend diuji. Bukan pentest penuh, load test, atau jaminan produksi.

QA menggunakan akun acak dan harness sementara (admin dibuat langsung melalui createAdmin), bukan endpoint provisioning produksi. Harness, akun/password, data QA dan build tidak disertakan ZIP. Produksi hanya CLI admin; tidak ada route `/qa/provision` pada backend yang dikirim.

Beberapa iterasi automation gagal karena semantics Flutter dan scroll/lazy rendering; run final dari backend baru lulus seluruh assertion di atas. Rate limiter produksi tetap aktif; pengulangan QA beruntun sebelumnya sempat menghasilkan kegagalan logout assertion setelah banyak request, lalu verifikasi diulang dengan state QA baru. Tidak ada limiter keamanan yang dinonaktifkan untuk paket.
