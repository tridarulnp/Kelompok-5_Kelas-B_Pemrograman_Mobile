# Flutter Campus Facility

Aplikasi aktual terintegrasi backend. Mulai dari [README paket](../README.md) untuk backend, admin CLI, API_BASE_URL, setup Android dan batasan pengujian. Dependency terkunci dalam pubspec.lock. Runtime memakai lib/data/* dan SessionGate; MockClient hanya ada dalam test/.

Jika SDK meminta regenerasi file platform yang diabaikan source control (misalnya gradlew/gradle-wrapper.jar), jalankan `flutter create --platforms=android,ios .` dari folder ini menggunakan SDK Flutter Anda, tinjau diff platform sebelum build. Jangan mengganti lib/ atau API_BASE_URL. iOS memerlukan macOS/Xcode dan signing Anda sendiri.
