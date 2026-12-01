# Client UI restoration

## Provenance and root cause

- Visual baseline: `c3f63389f1e2bcf6e4ba0fe075346bd0e926ad3b`, whose `campus_facility_app/lib/main.dart` preserves the original LAPOR KAMPUS welcome, role cards, student registration/login, teal/cyan dashboard, report list, analytics, settings and rounded detail sheet.
- `40ce384f5cc869fe762068456d494fbcd1fd2a7f` replaced 3,326 lines of original presentation in a redesign; `76e1cce14f4cbfdb22c4acd5471f294cd1c5215f` then used replacement sparse auth/list/profile/statistics screens for REST integration.
- The repair restores original widgets rather than introducing another redesign. Original placeholder/demo data and fake report creation are not restored.

## REST behavior preserved

Secure persisted sessions, explicit student/admin login, auth errors, non-JSON 401 invalidation, failed-logout retention, registration, profile read/save, complete paginated report listing, report search, multipart photo creation, protected photo bytes, report detail/update history, admin status plus response writes and dashboard totals are retained. Unsupported average-response/completion/satisfaction values explicitly say “Belum tersedia”. Category distribution is calculated from actual accessible reports.

## Verification

- Structural regression: original welcome/role/register/login/tab signatures absent before repair (FAIL), present after repair (PASS).
- Flutter 3.35.1 / Dart 3.9.0 on existing Windows SDK: analyze reports no issues; six tests pass, including restored registration API error handling and original dashboard/profile navigation. Web release build succeeds.
- Node 22.23.4: backend test suite passes both tests covering real multi-role lifecycle, session persistence, multipart PNGs, IDOR, upload validation, rollback, exact pagination/status counts and safe errors.
- ZIP excludes only backend runtime data (not `lib/data`), SDK/build/dependency caches, environment credentials and device-local properties. Fresh extraction validates all relative Dart imports.

## Limitations

Native Android/iOS runtime builds are not claimed. Browser interaction and visual-comparison evidence are maintained separately from the source package; source tests/build alone do not establish those flows.
