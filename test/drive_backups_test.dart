import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pochenette/features/backup/backup_codec.dart';
import 'package:pochenette/features/backup/drive_backups.dart';
import 'package:pochenette/features/backup/personal_backup.dart';

void main() {
  final budget = <String, dynamic>{
    'schemaVersion': 3, 'currencyCode': 'USD', 'countryCode': 'US',
    'wallets': [{'id': 'cash', 'provider': 'Espèces', 'balance': 1250, 'currencyCode': 'USD'}],
    'operations': [], 'charges': [], 'goals': [], 'debts': [],
  };
  Map<String, dynamic> metadata(String id, String platform, Uint8List bytes, String date) => {
    'id': id, 'name': 'PocheNette-00112233-4455-6677-8899-aabbccddeeff.pnbackup',
    'createdTime': date, 'size': '${bytes.length}',
    'appProperties': {'pochenetteBackup': '1', 'platform': platform, 'sha256': sha256.convert(bytes).toString()},
  };
  test('One encrypted format restores Android and iPhone backups including exact minor amounts', () async {
    final recovery = BackupCodec.newRecoveryKey();
    final android = await BackupCodec.encrypt(budget, recovery);
    final ios = await BackupCodec.encrypt(budget, recovery);
    final client = MockClient((request) async {
      expect(request.headers['Authorization'], 'Bearer test-token');
      expect(request.url.host, 'www.googleapis.com');
      if (request.url.path.endsWith('/files')) {
        expect(request.url.queryParameters['spaces'], 'appDataFolder');
        return http.Response(jsonEncode({'files': [
          metadata('android', 'android', android, '2026-11-25T12:00:00Z'),
          metadata('ios', 'ios', ios, '2026-11-26T12:00:00Z'),
          {'id': 'other', 'name': 'unrelated.txt'},
        ]}), 200);
      }
      expect(request.url.queryParameters['alt'], 'media');
      return http.Response.bytes(request.url.path.endsWith('/ios') ? ios : android, 200);
    });
    final drive = DriveBackups(client: client);
    addTearDown(drive.close);
    final copies = await drive.list('test-token');
    expect(copies.map((copy) => copy.platform), ['ios', 'android']);
    for (final copy in copies) {
      expect(await BackupCodec.decrypt(await drive.download(copy, 'test-token'), recovery), budget);
    }
  });
  test('Drive pagination preserves older phones and rejects repeating cursors', () async {
    final data = Uint8List.fromList([1, 2, 3]);
    final drive = DriveBackups(client: MockClient((request) async => http.Response(jsonEncode({
      'files': [metadata('copy', 'android', data, '2026-11-26T12:00:00Z')], 'nextPageToken': 'repeat',
    }), 200)));
    addTearDown(drive.close);
    await expectLater(drive.list('token'), throwsA(isA<DriveBackupException>()));
  });
  test('Download detects changed bytes before decryption and handles revoked Google access', () async {
    final bytes = Uint8List.fromList([1, 2, 3]);
    final copy = DriveBackup(id: 'copy', createdAt: DateTime.now(), size: 3, digest: sha256.convert(bytes).toString(), platform: 'ios');
    final tampered = DriveBackups(client: MockClient((_) async => http.Response.bytes([1, 2, 4], 200)));
    addTearDown(tampered.close);
    await expectLater(tampered.download(copy, 'token'), throwsFormatException);
    final revoked = DriveBackups(client: MockClient((_) async => http.Response('', 401)));
    addTearDown(revoked.close);
    await expectLater(revoked.list('token'), throwsA(isA<DriveBackupException>().having((e) => e.code, 'code', 'authorization-required')));
  });
  test('Cross-device recovery never accepts a wrong recovery code', () async {
    final bytes = await BackupCodec.encrypt(budget, BackupCodec.newRecoveryKey());
    await expectLater(BackupCodec.decrypt(bytes, BackupCodec.newRecoveryKey()), throwsFormatException);
  });
  test('Health distinguishes revoked access, local failure and a stale cloud copy', () {
    final now = DateTime.utc(2026, 11, 26, 12);
    expect(PersonalBackup.issue({'lastError': 'authorization-required'}), contains('Reconnecte'));
    expect(PersonalBackup.issue({'lastError': 'stage-failed'}), contains('toujours'));
    expect(PersonalBackup.issue({'automatic': true, 'lastCopyAt': now.subtract(const Duration(days: 3)).toIso8601String()}, now: now), contains('ancienne'));
    expect(PersonalBackup.issue({'automatic': true, 'lastCopyAt': now.toIso8601String()}, now: now), isNull);
    expect(PersonalBackup.issue({'automatic': false}), isNull);
  });
}
