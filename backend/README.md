# Campus Facility — Backend

Backend REST untuk fitur PDF “Daftar Fitur Aplikasi”, memakai Node.js 22, Express dan SQLite lokal. Tidak memerlukan Firebase, Docker, VPS tertentu, atau layanan berbayar.

**Status integrasi:** aplikasi Flutter sekarang benar-benar memakai REST API. Dashboard asli dipertahankan; auth, laporan, foto privat, profil dan statistik terhubung. Lihat [petunjuk aplikasi](../README.md) dan [verifikasi](../docs/VERIFICATION.md). Flutter analyzer, enam tes dan build web telah dijalankan; Android/iOS native belum dibuild/diuji.

## 1. Menjalankan

Prasyarat: Node **22.23.4** (disarankan versi persis ini), npm. `node:sqlite` bawaan Node 22 mengeluarkan `ExperimentalWarning`; ini peringatan runtime yang diketahui, bukan hasil test gagal. Tidak perlu compiler/driver native SQLite tambahan.

```sh
cd backend
npm ci
cp .env.example .env
npm run migrate
npm run admin
npm start
```

`npm run admin` menanyakan nama/email/password; password terminal disembunyikan dan tidak dicetak. Gunakan password sendiri minimal 10 karakter. Tidak ada admin default, demo seed, ataupun password tetap. Untuk otomasi, CLI juga menerima objek JSON `{name,email,password}` dari stdin; jangan menaruh password di argumen command/history atau mengirim file tersebut bersama proyek.

Terminal lain:

```sh
curl http://127.0.0.1:3000/api/v1/health
npm test
```

Health: `{"data":{"status":"ok"}}`. Migrasi otomatis saat server/CLI membuka database; perintah `migrate` tersedia agar pemeriksaan instalasi eksplisit dan aman diulang. Semua command dijalankan dari `backend/`. Untuk Windows, salin `.env.example` menjadi `.env` melalui Explorer/PowerShell `Copy-Item`.

Konfigurasi `.env`: `HOST=127.0.0.1`, `PORT=3000`, `DB_PATH=./data/campus.sqlite`, `UPLOAD_DIR=./data/photos`. Path relatif terhadap working directory. DB dan foto harus disimpan pada disk persisten milik operator. Simpan folder data privat; jangan sajikan melalui static web server. Stop server sebelum menyalin **seluruh** folder data untuk backup konsisten (termasuk WAL jika masih ada); restore DB dan foto sebagai satu set. Jangan menjalankan banyak instance pada folder data yang sama. SIGINT/SIGTERM menutup koneksi secara bersih.

## 2. Peta fitur PDF → implementasi

| Sumber | Fitur | Endpoint / bukti |
|---|---|---|
| Hal. 1 umum | Pilih role, registrasi mahasiswa, login/logout | `POST /auth/register`, `/auth/login`, `/auth/logout`; expected `selectedRole`, bukan pemberian hak |
| Hal. 1 mahasiswa | Dashboard jumlah & laporan terbaru | `GET /dashboard` otomatis hanya milik pengguna, lima terbaru |
| Hal. 1 mahasiswa | Buat laporan kategori/nama/lokasi/deskripsi, maks. 3 foto | `POST /reports` multipart `photos`; byte/MIME/batas diperiksa |
| Hal. 1 mahasiswa | Riwayat/filter/detail/foto/tanggapan | `GET /reports`, `/reports/:id`, `/reports/:id/photos/:photoId` hanya pemilik/admin |
| Hal. 1 mahasiswa | Lihat/ubah profil | `GET/PATCH /me` dengan whitelist kolom |
| Hal. 1–2 admin | Dashboard, semua laporan, pencarian/filter | `GET /dashboard`, `/reports?q=...&status=...` |
| Hal. 2 admin | Status & catatan petugas | `PATCH /reports/:id/status`; riwayat immutable, update DB atomik |
| Hal. 2 admin | Donut jumlah/persentase per periode | `GET /statistics?from=...&to=...`; data grafik, bukan rendering UI |
| Hal. 2 admin | Lihat/ubah profil | `GET/PATCH /me` |

Keputusan bagian yang tidak ditentukan PDF:
- Foto **0–3**, maksimal **5 MiB/file**, PNG/JPEG/WebP; pemeriksaan signature/struktur dasar dan kesesuaian MIME, bukan antivirus/full image decoder. SVG/executable/tulisan yang diganti ekstensi ditolak. Nama file server acak, nama/path dari client tidak dipakai. Upload gagal tidak meninggalkan file maupun laporan; crash listrik tepat di antara tulis file/commit dapat meninggalkan orphan file yang perlu dibersihkan operator setelah mencocokkan tabel `report_photos` (jangan menghapus file terdaftar).
- Kategori free text 2–100 karakter karena PDF tidak menetapkan daftar kategori. Nama/lokasi 2–200; deskripsi 5–5000. Nama profil 2–100, NIM 1–40, prodi 2–100, email valid ≤254, password 10–128. Tidak ada perubahan password karena PDF hanya meminta ubah profil.
- Status persis `pending,inProgress,completed,rejected`. Admin boleh pindah ke status valid mana pun (termasuk langsung selesai/reopen); PDF tidak menetapkan state machine. Usulan transisi konservatif discovery **tidak** dipaksakan. Status sama harus disertai respons nonkosong; response-only didukung.
- Statistik menghitung laporan **dibuat** dalam periode berdasarkan **status saat ini**, bukan rekonstruksi status masa lalu. `from` inklusif / `to` eksklusif; ISO UTC berakhiran `Z`, `from < to`. Tidak dikirim berarti semua waktu. Rate = completed/total ×100, denominator nol menghasilkan nol.
- Registrasi selalu student; admin hanya CLI. Email dinormalisasi lowercase, NIM unik. Profil tidak dapat mengubah role/id/password. Student tidak menerima email/NIM pelapor lain dalam laporan.

## 3. Kontrak API

Lihat [API.md](API.md) dan [examples.http](examples.http). Prefix `/api/v1`; bearer wajib kecuali health/register/login. JSON sukses `{data:...}`, daftar menambah `meta:{page,pageSize,total,totalPages}`. Error `{error:{code,message,fields}}`; 400 JSON rusak, 401 belum login/sesi berakhir, 403 role, 404 tidak ada/tidak dimiliki, 409 email/NIM duplikat, 413 batas ukuran/jumlah, 415 format foto, 422 input, 429 rate limit, 500 internal tanpa SQL/stack/credential.

List default 20/maksimal 100, page 1–1000000; urutan createdAt DESC lalu id DESC. `q` literal (wildcard SQL tidak dieksekusi), mencari kode/nama/lokasi/deskripsi. Body JSON maksimum 32 KiB; multipart maksimum 3 file + 4 kolom (15 MiB file total ditambah bounded fields). Session acak 256 bit berlaku 7 hari, hanya SHA-256 disimpan; logout menghapus sesi aktif. Password scrypt dengan salt acak. Auth limit 20 request/IP/15 menit, global 300/IP/menit. Limiter in-memory per proses, reset saat restart; untuk penggunaan publik perlu reverse proxy trusted dengan batas koneksi/body dan shared limiter bila multi-instance. Aplikasi sengaja tidak mempercayai header `X-Forwarded-For` sembarang.

## 4. Aplikasi Flutter terintegrasi

Source yang dijalankan adalah `campus_facility_app/lib/`, bukan template adapter. `SessionGate` memulihkan secure session dan memanggil `/me` sebelum dashboard. Login memilih role, registrasi hanya mahasiswa, 401 menghapus sesi/cache dan kembali ke auth. Semua navigasi membuka layar yang memanggil API. Dashboard menggunakan `RestReportRepository`; foto diambil sebagai bytes dengan Authorization, bukan token dalam URL. Detail admin menyimpan status/tanggapan lalu GET ulang. Gagal logout tidak disebut sukses; POST timeout tidak diulang otomatis.

Lihat [README utama](../README.md) untuk `API_BASE_URL`, emulator, LAN, web same-origin dan batasan native. `integration/dart` adalah salinan referensi dari adapter aplikasi, bukan langkah instalasi tambahan.

## 5. Verifikasi

`npm test` memakai temporary directory, DB SQLite baru, HTTP port acak dan fixture PNG valid; tidak memakai/menghapus data operator. Dua tes integrasi menguji siklus multi-role dan kasus negatif: kosong/tipe salah/password salah/duplikat, privilege escalation, IDOR laporan/foto, tiga foto asli, empat/oversize/forged/MIME mismatch, rollback trigger SQL + cleanup file, profil, pencarian/status/paginasi, statistik batas waktu/angka nol/persentase, logout/revocation/expired session, restart/persistence, malformed/large JSON, rate limit. Log hasil rilis ada di `evidence/`; instalasi ZIP diekstrak ulang dan `npm ci`, test, migrate, create admin dan server health benar-benar dijalankan.

Keterbatasan: bukan pentest penuh/load test, tidak ada virus scanner, Android/iOS native belum dibuild/diuji (analyzer, tes Flutter dan web build sudah diuji). SQLite/file upload synchronous dan limiter per proses cocok untuk tugas/kampus skala kecil; jangan memosisikannya sebagai backend high-throughput multi-instance tanpa pengujian lanjutan. ZIP tidak membawa node_modules, .env, DB/foto runtime, .git atau catatan internal.
