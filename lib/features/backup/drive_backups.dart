import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'backup_codec.dart';

class DriveBackup {
  const DriveBackup({
    required this.id,
    required this.createdAt,
    required this.size,
    required this.digest,
    required this.platform,
  });
  final String id;
  final DateTime createdAt;
  final int size;
  final String digest;
  final String platform;
}

class DriveBackupException implements Exception {
  const DriveBackupException(this.code);
  final String code;
}

/// The same appDataFolder and encrypted file format are used on Android and iOS.
/// Only the user's Google Drive is contacted. No PocheNette service is involved.
class DriveBackups {
  DriveBackups({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;
  static const scope = 'https://www.googleapis.com/auth/drive.appdata';
  static const marker = 'pochenetteBackup';
  static final _filename = RegExp(r'^PocheNette-[0-9a-fA-F-]{36}\.pnbackup$');

  Future<List<DriveBackup>> list(String token) async {
    final copies = <DriveBackup>[];
    final visited = <String>{};
    String? page;
    do {
      final uri = Uri.https('www.googleapis.com', '/drive/v3/files', {
        'spaces': 'appDataFolder',
        'q':
            "trashed = false and appProperties has { key='$marker' and value='1' }",
        'fields': 'nextPageToken,files(id,name,size,createdTime,appProperties)',
        'orderBy': 'createdTime desc',
        'pageSize': '100',
        'pageToken': ?page,
      });
      final response = await _client
          .get(uri, headers: _headers(token))
          .timeout(const Duration(seconds: 30));
      _check(response.statusCode);
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      for (final raw in body['files'] as List? ?? const []) {
        if (raw is! Map) continue;
        final props = raw['appProperties'];
        final size = int.tryParse('${raw['size']}');
        final created = DateTime.tryParse('${raw['createdTime']}');
        final digest = props is Map ? props['sha256'] : null;
        if (raw['id'] is! String ||
            !_filename.hasMatch('${raw['name']}') ||
            created == null ||
            size == null ||
            size <= 0 ||
            size > BackupCodec.maxBytes * 2 ||
            digest is! String ||
            !RegExp(r'^[a-f0-9]{64}$').hasMatch(digest)) {
          continue;
        }
        copies.add(
          DriveBackup(
            id: raw['id'] as String,
            createdAt: created,
            size: size,
            digest: digest,
            platform: props['platform'] == 'ios'
                ? 'ios'
                : props['platform'] == 'android'
                ? 'android'
                : 'unknown',
          ),
        );
      }
      page = body['nextPageToken'] as String?;
      if (page != null && !visited.add(page)) {
        throw const DriveBackupException('invalid-response');
      }
      if (visited.length > 100) {
        throw const DriveBackupException('too-many-copies');
      }
    } while (page != null);
    copies.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return copies;
  }

  Future<Uint8List> download(DriveBackup copy, String token) async {
    final request = http.Request(
      'GET',
      Uri.https(
        'www.googleapis.com',
        '/drive/v3/files/${Uri.encodeComponent(copy.id)}',
        {'alt': 'media'},
      ),
    );
    request.headers.addAll(_headers(token));
    final response = await _client
        .send(request)
        .timeout(const Duration(seconds: 30));
    _check(response.statusCode);
    if ((response.contentLength ?? 0) > BackupCodec.maxBytes * 2) {
      throw const FormatException('Sauvegarde trop volumineuse');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream.timeout(
      const Duration(seconds: 30),
    )) {
      if (bytes.length + chunk.length > BackupCodec.maxBytes * 2) {
        throw const FormatException('Sauvegarde trop volumineuse');
      }
      bytes.add(chunk);
    }
    final result = bytes.takeBytes();
    if (result.length != copy.size ||
        sha256.convert(result).toString() != copy.digest) {
      throw const FormatException('Sauvegarde endommagée');
    }
    return result;
  }

  static Map<String, String> _headers(String token) => {
    'Authorization': 'Bearer $token',
  };
  static void _check(int status) {
    if (status == 401 || status == 403) {
      throw const DriveBackupException('authorization-required');
    }
    if (status == 404) throw const DriveBackupException('not-found');
    if (status < 200 || status >= 300) {
      throw const DriveBackupException('network');
    }
  }

  void close() => _client.close();
}
