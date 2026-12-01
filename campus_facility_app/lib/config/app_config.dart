/// Pusat konfigurasi tunggal aplikasi (Single Source of Truth).
///
/// Seluruh kredensial & endpoint dibaca dari `--dart-define` atau
/// `--dart-define-from-file=.env.json` agar TIDAK ADA hardcode di kode sumber.
///
/// Contoh jalankan:
/// ```bash
/// flutter run --dart-define-from-file=.env.json
/// ```
class AppConfig {
  final String cloudinaryCloudName;
  final String cloudinaryUploadPreset;
  final String cloudinaryFolder;
  final String firebaseProjectId;
  final String firebaseWebApiKey;

  const AppConfig({
    required this.cloudinaryCloudName,
    required this.cloudinaryUploadPreset,
    required this.cloudinaryFolder,
    required this.firebaseProjectId,
    required this.firebaseWebApiKey,
  });

  /// Membaca konfigurasi runtime dari environment compile-time (`--dart-define`).
  factory AppConfig.fromEnvironment() {
    return const AppConfig(
      cloudinaryCloudName: String.fromEnvironment('CLOUDINARY_CLOUD_NAME'),
      cloudinaryUploadPreset: String.fromEnvironment('CLOUDINARY_UPLOAD_PRESET'),
      cloudinaryFolder: String.fromEnvironment(
        'CLOUDINARY_FOLDER',
        defaultValue: 'silapor_sarpras',
      ),
      firebaseProjectId: String.fromEnvironment('FIREBASE_PROJECT_ID'),
      firebaseWebApiKey: String.fromEnvironment('FIREBASE_WEB_API_KEY'),
    );
  }

  bool get isCloudinaryConfigured =>
      cloudinaryCloudName.trim().isNotEmpty &&
      cloudinaryUploadPreset.trim().isNotEmpty;

  bool get isFirestoreConfigured => firebaseProjectId.trim().isNotEmpty;

  bool get isFirebaseAuthConfigured => firebaseWebApiKey.trim().isNotEmpty;

  /// Endpoint resmi Cloudinary Unsigned Upload API.
  Uri get cloudinaryUploadUri => Uri.parse(
        'https://api.cloudinary.com/v1_1/${cloudinaryCloudName.trim()}/image/upload',
      );

  /// Endpoint resmi Cloud Firestore REST API untuk koleksi tertentu.
  Uri firestoreCollectionUri(String collection) => Uri.parse(
        'https://firestore.googleapis.com/v1/projects/${firebaseProjectId.trim()}/databases/(default)/documents/$collection',
      );

  /// Endpoint resmi Cloud Firestore REST API untuk dokumen tertentu.
  Uri firestoreDocumentUri(String collection, String docId) => Uri.parse(
        'https://firestore.googleapis.com/v1/projects/${firebaseProjectId.trim()}/databases/(default)/documents/$collection/$docId',
      );

  /// Endpoint resmi Firebase Identity Toolkit (Auth Sign-In / Sign-Up).
  Uri firebaseAuthUri(String action) => Uri.parse(
        'https://identitytoolkit.googleapis.com/v1/accounts:$action?key=${firebaseWebApiKey.trim()}',
      );
}
