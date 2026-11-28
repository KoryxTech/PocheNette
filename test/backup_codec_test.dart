import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:pochenette/features/backup/backup_codec.dart';

void main() {
  final snapshot = <String, dynamic>{
    'schemaVersion': 3,
    'countryCode': 'CM',
    'currencyCode': 'XAF',
    'wallets': [
      {'id': 'cash', 'provider': 'Secret wallet', 'balance': 12345},
    ],
    'operations': [],
    'charges': [],
    'goals': [],
    'debts': [],
  };
  test(
    'Authenticated encrypted backup round trips without exposing data',
    () async {
      final key = BackupCodec.newRecoveryKey();
      final bytes = await BackupCodec.encrypt(snapshot, key);
      expect(utf8.decode(bytes), isNot(contains('Secret wallet')));
      expect(utf8.decode(bytes), isNot(contains(key)));
      expect(await BackupCodec.decrypt(bytes, key), snapshot);
      expect(await BackupCodec.encrypt(snapshot, key), isNot(bytes));
    },
  );
  test('Wrong recovery key and modified ciphertext are rejected', () async {
    final key = BackupCodec.newRecoveryKey();
    final bytes = await BackupCodec.encrypt(snapshot, key);
    await expectLater(
      BackupCodec.decrypt(bytes, BackupCodec.newRecoveryKey()),
      throwsFormatException,
    );
    final envelope = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    final ciphertext = base64Decode(envelope['data'] as String);
    ciphertext[0] ^= 1;
    envelope['data'] = base64Encode(ciphertext);
    await expectLater(
      BackupCodec.decrypt(
        Uint8List.fromList(utf8.encode(jsonEncode(envelope))),
        key,
      ),
      throwsFormatException,
    );
  });
  test('Future schemas and invalid records are rejected before restore', () {
    expect(
      () => BackupCodec.validate({...snapshot, 'schemaVersion': 99}),
      throwsFormatException,
    );
    expect(
      () => BackupCodec.validate({
        ...snapshot,
        'operations': [
          {'wallet': 'cash', 'delta': '12'},
        ],
      }),
      throwsFormatException,
    );
    expect(
      () => BackupCodec.validate({
        ...snapshot,
        'goals': [
          {
            'payments': [
              {'amount': '12', 'at': 0},
            ],
          },
        ],
      }),
      throwsFormatException,
    );
  });
}
