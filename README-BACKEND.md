# Campus Facility — paket terintegrasi

Mulai dari [README.md](README.md) untuk aplikasi Flutter yang sudah tersambung API. Petunjuk backend lengkap: [backend/README.md](backend/README.md). Kontrak: [backend/API.md](backend/API.md).

`campus_facility_app/lib/main.dart` tidak lagi memilih mock repository. `lib/screens.dart` dan `lib/data/` menjalankan flow API nyata. `integration/dart/` hanya salinan referensi yang disinkronkan, bukan deliverable pengganti integrasi widget.

Bukti dan batasan ada di [docs/VERIFICATION.md](docs/VERIFICATION.md). Build web dan runtime browser diuji; Android/iOS native belum diuji.
