import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../domain/apk_verification.dart';

/// An APK that is on the phone, whole, and ready for the installer.
class ApkDownload {
  const ApkDownload({
    required this.file,
    required this.sha256,
    required this.sizeBytes,
  });

  final File file;
  final String sha256;
  final int sizeBytes;
}

/// A download that cannot be installed, with the reason in the words the
/// student sees. Every failure path in the flow raises this and nothing else.
class ApkDownloadException implements Exception {
  const ApkDownloadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Downloads the APK the manifest points at into the app's own cache, reporting
/// progress, and refuses to hand back a file that is not exactly the published
/// one.
class ApkDownloader {
  const ApkDownloader();

  Future<ApkDownload> download({
    required Uri url,
    required Directory cacheDirectory,
    String fileName = 'madarek-update.apk',
    int? expectedSize,
    String? expectedSha256,
    void Function(double progress)? onProgress,
  }) async {
    if (url.scheme != 'https') {
      throw const ApkDownloadException('رابط التحديث مش آمن، فمش هحمّله.');
    }
    final directory = Directory('${cacheDirectory.path}/updates');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    IOSink? sink;
    File? target;
    try {
      final request = await client.getUrl(url);
      request.headers.set(HttpHeaders.userAgentHeader, 'madarek-updater');
      final response = await request.close().timeout(const Duration(seconds: 20));
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw ApkDownloadException(
          response.statusCode == HttpStatus.notFound
              ? 'ملف التحديث مش موجود على السيرفر. كلّم مدرسك أو جرّب بعدين.'
              : 'السيرفر رفض تحميل التحديث (${response.statusCode}).',
        );
      }
      final total = expectedSize ?? response.contentLength;
      await directory.create(recursive: true);
      target = File('${directory.path}/$fileName');
      if (await target.exists()) await target.delete();
      sink = target.openWrite();
      final bytes = BytesBuilder(copy: false);
      var received = 0;
      await for (final chunk in response.timeout(const Duration(seconds: 30))) {
        bytes.add(chunk);
        sink.add(chunk);
        received += chunk.length;
        if (onProgress != null && total > 0) {
          onProgress((received / total).clamp(0.0, 1.0));
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;
      final digest = sha256.convert(bytes.takeBytes()).toString();
      final reason = verifyDownload(
        actualSize: received,
        actualSha256: digest,
        expectedSize: expectedSize,
        expectedSha256: expectedSha256,
      );
      if (reason != null) {
        await target.delete();
        throw ApkDownloadException(reason);
      }
      return ApkDownload(file: target, sha256: digest, sizeBytes: received);
    } on ApkDownloadException {
      rethrow;
    } on SocketException {
      throw const ApkDownloadException(
        'مفيش إنترنت. اتأكد من الاتصال وحاول تاني.',
      );
    } on HttpException {
      throw const ApkDownloadException(
        'التحميل اتقطع. اتأكد من الاتصال وحاول تاني.',
      );
    } on TimeoutException {
      throw const ApkDownloadException(
        'التحميل واقف من غير رد. حاول تاني.',
      );
    } finally {
      client.close(force: true);
      if (sink != null) await sink.close();
    }
  }
}
