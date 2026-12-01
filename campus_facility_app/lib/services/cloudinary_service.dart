import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../config/app_config.dart';
import '../core/app_exceptions.dart';

class CloudinaryUploadResult {
  final String secureUrl;
  final String publicId;
  final String fileName;

  const CloudinaryUploadResult({
    required this.secureUrl,
    required this.publicId,
    required this.fileName,
  });
}

/// Service unggah media tunggal ke Cloudinary (Single Source of Truth).
/// Tidak ada fallback lokal atau URL dummy — wajib melalui Cloudinary API resmi.
class CloudinaryService {
  static const int maxFileSizeBytes = 10 * 1024 * 1024; // 10 MB

  final AppConfig config;
  final http.Client _client;

  CloudinaryService({
    required this.config,
    http.Client? client,
  }) : _client = client ?? http.Client();

  Future<CloudinaryUploadResult> uploadPhoto({
    required XFile file,
    required String reportCode,
  }) async {
    if (!config.isCloudinaryConfigured) {
      throw const AppConfigException(
        code: 'CLOUDINARY_NOT_CONFIGURED',
        message:
            'Konfigurasi Cloudinary belum diisi. Jalankan dengan --dart-define-from-file=.env.json (CLOUDINARY_CLOUD_NAME & CLOUDINARY_UPLOAD_PRESET).',
      );
    }

    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      throw const CloudinaryUploadException(
        code: 'EMPTY_IMAGE_FILE',
        message: 'Berkas foto kosong dan tidak dapat diunggah.',
      );
    }
    if (bytes.length > maxFileSizeBytes) {
      throw const CloudinaryUploadException(
        code: 'FILE_TOO_LARGE',
        message: 'Ukuran foto melebihi batas maksimal 10 MB.',
      );
    }

    final safeCode = reportCode.trim().isEmpty
        ? 'general'
        : reportCode.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_-]'), '_');
    final safeFileName = file.name.trim().isNotEmpty
        ? file.name.trim()
        : '${safeCode}_${DateTime.now().millisecondsSinceEpoch}.jpg';

    final request = http.MultipartRequest('POST', config.cloudinaryUploadUri)
      ..fields['upload_preset'] = config.cloudinaryUploadPreset.trim()
      ..fields['folder'] = '${config.cloudinaryFolder.trim()}/$safeCode'
      ..files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: safeFileName,
        ),
      );

    final http.Response response;
    try {
      final streamed = await _client.send(request);
      response = await http.Response.fromStream(streamed);
    } catch (e) {
      throw CloudinaryUploadException(
        code: 'NETWORK_ERROR',
        message: 'Gagal terhubung ke server Cloudinary: $e',
      );
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final secureUrl = body['secure_url']?.toString() ?? '';
      final publicId = body['public_id']?.toString() ?? '';

      if (secureUrl.isEmpty || !secureUrl.startsWith('https://')) {
        throw const CloudinaryUploadException(
          code: 'INVALID_CLOUDINARY_RESPONSE',
          message: 'Respons Cloudinary tidak menyertakan secure_url yang valid.',
        );
      }

      return CloudinaryUploadResult(
        secureUrl: secureUrl,
        publicId: publicId,
        fileName: safeFileName,
      );
    }

    String detail = 'HTTP ${response.statusCode}';
    try {
      final errBody = jsonDecode(response.body) as Map<String, dynamic>;
      final errObj = errBody['error'];
      if (errObj is Map<String, dynamic> && errObj['message'] != null) {
        detail = errObj['message'].toString();
      }
    } catch (_) {}

    throw CloudinaryUploadException(
      code: 'UPLOAD_REJECTED',
      statusCode: response.statusCode,
      message: 'Upload Cloudinary ditolak: $detail',
    );
  }
}
