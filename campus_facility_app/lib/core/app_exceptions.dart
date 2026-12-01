/// Hierarki exception terstruktur agar error mudah dilacak & di-maintain.
sealed class AppException implements Exception {
  final String code;
  final String message;
  final int? statusCode;

  const AppException({
    required this.code,
    required this.message,
    this.statusCode,
  });

  @override
  String toString() => message;
}

class AppConfigException extends AppException {
  const AppConfigException({
    required super.code,
    required super.message,
  });
}

class CloudinaryUploadException extends AppException {
  const CloudinaryUploadException({
    required super.code,
    required super.message,
    super.statusCode,
  });
}

class AuthFailureException extends AppException {
  const AuthFailureException({
    required super.code,
    required super.message,
    super.statusCode,
  });
}

class RepositoryException extends AppException {
  const RepositoryException({
    required super.code,
    required super.message,
    super.statusCode,
  });
}
