# REST API v1

Base URL `http://127.0.0.1:3000/api/v1`. Semua key JSON camelCase, ID string UUID, tanggal UTC ISO-8601. Header protected: `Authorization: Bearer <token>`. `Content-Type: application/json`, kecuali upload multipart.

## Endpoint

| Method | Path | Role | Body / hasil data |
|---|---|---|---|
| GET | /health | publik | `{status:"ok"}` |
| POST | /auth/register | publik | `name,nim,studyProgram,email,password` → 201 `{user,token,expiresAt}` |
| POST | /auth/login | publik | `email,password,selectedRole?` (`student`/`admin`, hanya check) → `{user,token,expiresAt}` |
| POST | /auth/logout | login | `{}` → `{loggedOut:true}`; token saat ini dicabut |
| GET | /me | login | user |
| PATCH | /me | login | subset `name,email,nim,studyProgram` → user; admin hanya name/email |
| GET | /reports | login | query di bawah → array report + meta; student selalu own |
| POST | /reports | student | multipart category,facilityName,location,description; photos 0–3 → 201 report; JSON kolom sama juga boleh tanpa foto |
| GET | /reports/:id | owner/admin | report lengkap termasuk updates/photos |
| GET | /reports/:id/photos/:photoId | owner/admin | byte foto, Content-Type terverifikasi; bukan JSON sukses |
| PATCH | /reports/:id/status | admin | `{status?,response?}` → report; wajib ada perubahan/response nonkosong |
| GET | /dashboard | login | `{stats,recentReports}`; max 5 terbaru, role scoped |
| GET | /statistics | admin | `{stats,percentages,period:{from,to}}` |

Query `/reports`: `status` salah satu `pending,inProgress,completed,rejected`; `q` 1–100 karakter; `page` integer 1–1000000 (default 1), `pageSize` 1–100 (default 20), `from`/`to` timestamp UTC. Semua query unknown/repeated yang tidak valid ditolak. `/dashboard` dan `/statistics` menerima filter `status,q,from,to`; `page/pageSize` tidak mengubah agregat. Periode berdasarkan waktu pembuatan, bukan update. `from` inclusive, `to` exclusive. Tanggal kalender tidak valid ditolak.

Sukses tunggal `{ "data": ... }`. Sukses daftar:

```json
{"data":[],"meta":{"page":1,"pageSize":20,"total":0,"totalPages":0}}
```

User: `id,name,email,nim,studyProgram,role,createdAt` (nim/prodi null untuk admin). Tidak pernah ada passwordHash/sessionHash.

Report:

```json
{
  "id":"uuid", "code":"CF-<server random>",
  "facilityName":"AC Kelas A", "title":"AC Kelas A",
  "location":"Gedung A", "category":"Elektronik",
  "description":"AC tidak dingin", "status":"pending",
  "reporterId":"uuid", "reporterName":"Nama Mahasiswa",
  "createdAt":"2026-11-30T00:00:00.000Z",
  "updatedAt":"2026-11-30T00:00:00.000Z",
  "photos":[{"id":"uuid","url":"/api/v1/reports/uuid/photos/uuid","mime":"image/png","size":68}],
  "imageUrl":"/api/v1/reports/uuid/photos/uuid",
  "officerResponse":null,
  "updates":[]
}
```

Contoh bentuk kontrak, bukan data demo yang otomatis diisi. `imageUrl` string kosong jika tanpa foto, `title` alias facilityName. `timeAgo` dihitung client. Update history berisi `id,oldStatus,status,response,officerName,createdAt`; response null bila hanya status berubah. officerResponse menyimpan respons nonnull terbaru. Semua status valid boleh diganti admin; transisi yang tidak disebut PDF tidak dibatasi secara spekulatif.

Stats: `total,pending,inProgress,completed,rejected,resolutionRate`; resolutionRate dan percentages (empat key status) angka persen 0–100, nol saat total nol. Persentase belum dibulatkan; pembulatan display dilakukan client. Dashboard menggunakan owner scope untuk student dan semua data untuk admin.

Input server-owned yang tidak diizinkan (`ownerId`, `role`, `status` saat create, dll.) ditolak 422. Foto tidak menerima path server dari client. MIME harus image/png/jpeg/webp **dan** signature/struktur dasar byte cocok; 5 MiB/file. PDF tidak mewajibkan minimal satu foto.

## Error

```json
{"error":{"code":"VALIDATION_ERROR","message":"Data tidak valid","fields":{"name":"2–100 karakter diperlukan"}}}
```

400 INVALID_JSON, 401 UNAUTHENTICATED/INVALID_CREDENTIALS, 403 FORBIDDEN/ROLE_MISMATCH, 404 NOT_FOUND (juga untuk laporan/foto orang lain), 409 CONFLICT, 413 PAYLOAD_TOO_LARGE, 415 UNSUPPORTED_MEDIA, 422 VALIDATION_ERROR/UPLOAD_REJECTED, 429 RATE_LIMITED, 500 INTERNAL_ERROR. Error selalu JSON; `fields` dapat objek kosong. Jangan menjadikan message sebagai enum, pakai status/code.

Rate limit auth 20/15 menit/IP, keseluruhan 300/menit/IP; 429 menyertakan Retry-After ketika bucket IP habis. Token 7 hari, logout revoke current session. Tidak ada endpoint delete/report edit karena PDF tidak meminta. HTTPS diperlukan di luar local development.
