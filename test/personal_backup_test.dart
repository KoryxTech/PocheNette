import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pochenette/security.dart';
import 'package:pochenette/features/backup/personal_backup.dart';
import 'package:pochenette/features/backup/backup_codec.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const local = MethodChannel('test/secure');
  const backup = MethodChannel('pochenette/backup');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() {
    messenger.setMockMethodCallHandler(local, null);
    messenger.setMockMethodCallHandler(backup, null);
  });
  test(
    'Unavailable secure storage does not generate a replacement recovery key',
    () async {
      var writes = 0;
      messenger.setMockMethodCallHandler(local, (call) async {
        if (call.method == 'secureGet') throw PlatformException(code: 'SECURE');
        writes++;
        return null;
      });
      await expectLater(
        PersonalBackup(AppLock(local)).recoveryKey(),
        throwsA(isA<PlatformException>()),
      );
      expect(writes, 0);
    },
  );
  test('Failed restoration preserves previous recovery key', () async {
    var key = BackupCodec.newRecoveryKey();
    final previous = key;
    final incoming = BackupCodec.newRecoveryKey();
    messenger.setMockMethodCallHandler(local, (call) async {
      if (call.method == 'secureGet') return key;
      if (call.method == 'secureSet') {
        key = (call.arguments as Map)['value'] as String;
      }
      return null;
    });
    await expectLater(
      PersonalBackup(AppLock(local)).restoreVerified({}, incoming, (_) async {
        expect(key, incoming);
        throw StateError('Local save failed');
      }),
      throwsStateError,
    );
    expect(key, previous);
  });
  test('Staging identifies both the content and the recovery key', () async {
    var key = BackupCodec.newRecoveryKey();
    final fingerprints = <String>[];
    messenger.setMockMethodCallHandler(
      local,
      (call) async => call.method == 'secureGet' ? key : null,
    );
    messenger.setMockMethodCallHandler(backup, (call) async {
      if (call.method == 'status') return {'automatic': true};
      if (call.method == 'stage') {
        fingerprints.add((call.arguments as Map)['fingerprint'] as String);
      }
      return null;
    });
    final service = PersonalBackup(AppLock(local));
    final state = {'wallets': [], 'operations': [], 'charges': [], 'goals': []};
    await service.stage(state);
    await service.stage(jsonDecode(jsonEncode(state)) as Map<String, dynamic>);
    key = BackupCodec.newRecoveryKey();
    await service.stage(state);
    expect(fingerprints[0], fingerprints[1]);
    expect(fingerprints[2], isNot(fingerprints[0]));
  });
}
