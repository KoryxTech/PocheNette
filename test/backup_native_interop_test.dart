import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pochenette/features/backup/backup_codec.dart';

void main() {
  if (!Platform.isMacOS) return;
  late Directory temporary;
  late String executable;
  final snapshot = <String, dynamic>{
    'schemaVersion': 4,
    'wallets': [
      {
        'id': 'crypto',
        'provider': 'crypto',
        'currencyCode': 'USDT',
        'balance': 1234567,
      },
    ],
    'operations': [],
    'charges': [],
    'goals': [],
    'debts': [],
  };
  setUpAll(() async {
    temporary = await Directory.systemTemp.createTemp(
      'pochenette-cipher-test-',
    );
    executable = '${temporary.path}/cipher';
    final result = await Process.run('xcrun', [
      'swiftc',
      'ios/Runner/BackupCipher.swift',
      'test/native_backup_cipher/main.swift',
      '-o',
      executable,
    ]);
    expect(result.exitCode, 0, reason: result.stderr.toString());
  });
  tearDownAll(() async => temporary.delete(recursive: true));

  Future<ProcessResult> native(
    String operation,
    Map<String, String> input,
  ) async {
    final process = await Process.start(executable, [operation]);
    process.stdin.write(jsonEncode(input));
    await process.stdin.close();
    final output = utf8.decodeStream(process.stdout);
    final error = utf8.decodeStream(process.stderr);
    return ProcessResult(
      process.pid,
      await process.exitCode,
      await output,
      await error,
    );
  }

  test(
    'Android backup decrypts with the actual iOS CryptoKit implementation',
    () async {
      final key = BackupCodec.newRecoveryKey();
      final envelope =
          jsonDecode(utf8.decode(await BackupCodec.encrypt(snapshot, key)))
              as Map<String, dynamic>;
      final input = {
        'key': base64Encode(base64Url.decode(base64Url.normalize(key))),
        for (final field in ['data', 'mac', 'nonce'])
          field: envelope[field] as String,
      };
      final result = await native('open', input);
      expect(result.exitCode, 0);
      final clear =
          jsonDecode(
                utf8.decode(
                  base64Decode(
                    (jsonDecode(result.stdout as String) as Map)['clear']
                        as String,
                  ),
                ),
              )
              as Map;
      expect(clear['snapshot'], snapshot);
      final altered = base64Decode(input['data']!);
      altered[0] ^= 1;
      expect(
        (await native('open', {
          ...input,
          'data': base64Encode(altered),
        })).exitCode,
        isNot(0),
      );
      expect(
        (await native('open', {
          ...input,
          'key': base64Encode(List.filled(32, 0)),
        })).exitCode,
        isNot(0),
      );
    },
  );

  test(
    'iOS CryptoKit backup restores on Android with the same recovery code',
    () async {
      final key = BackupCodec.newRecoveryKey();
      final result = await native('seal', {
        'key': base64Encode(base64Url.decode(base64Url.normalize(key))),
        'clear': base64Encode(
          utf8.encode(jsonEncode({'app': 'pochenette', 'snapshot': snapshot})),
        ),
      });
      expect(result.exitCode, 0);
      final envelope = {
        'app': 'pochenette',
        'version': 1,
        'cipher': 'AES-256-GCM',
        ...jsonDecode(result.stdout as String) as Map<String, dynamic>,
      };
      final bytes = Uint8List.fromList(utf8.encode(jsonEncode(envelope)));
      expect(await BackupCodec.decrypt(bytes, key), snapshot);
      await expectLater(
        BackupCodec.decrypt(bytes, BackupCodec.newRecoveryKey()),
        throwsFormatException,
      );
    },
  );
}
