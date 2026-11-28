import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

import '../../security.dart';
import 'backup_codec.dart';
import 'drive_account.dart';
import 'drive_backups.dart';

/// Only encrypted files leave the application, through the user's file provider.
class PersonalBackup {
  PersonalBackup(this.lock, {DriveBackups? drive})
    : drive = drive ?? DriveBackups();
  final AppLock lock;
  final DriveBackups drive;
  final ValueNotifier<Map<String, dynamic>> health = ValueNotifier({});
  static const channel = MethodChannel('pochenette/backup');
  Future<void> _staging = Future<void>.value();

  Future<Map<String, dynamic>> status() async {
    final result = Map<String, dynamic>.from(
      await channel.invokeMapMethod<String, dynamic>('status') ?? {},
    );
    health.value = result;
    return result;
  }

  static String? issue(Map<String, dynamic> state, {DateTime? now}) {
    if (state['lastError'] == 'authorization-required') {
      return 'Reconnecte Google Drive pour protéger tes données.';
    }
    if (state['lastError'] != null) {
      return 'La sauvegarde a échoué. Tes données sont toujours sur ce téléphone.';
    }
    if (state['automatic'] == true) {
      final date = DateTime.tryParse(state['lastCopyAt'] as String? ?? '');
      final attempt = DateTime.tryParse(
        state['lastAttemptAt'] as String? ?? '',
      );
      final current = now ?? DateTime.now();
      if (date != null &&
              current.difference(date) > const Duration(hours: 48) ||
          date == null &&
              attempt != null &&
              current.difference(attempt) > const Duration(minutes: 15)) {
        return 'Ta dernière sauvegarde est trop ancienne. Vérifie la connexion.';
      }
    }
    return null;
  }

  Future<bool> connectDrive() async {
    final account = await DriveAccount.shared.connect();
    if (account == null) return false;
    // Tokens are transient. Only the account identity and public iOS client ID are persisted.
    await channel.invokeMethod<void>('configureDrive', {
      'accountId': account['accountId'],
      'email': account['email'],
      'iosClientId': account['iosClientId'],
    });
    await status();
    return true;
  }

  Future<void> disconnectDrive() async {
    await channel.invokeMethod<void>('disconnectDrive');
    await DriveAccount.shared.signOut();
    await status();
  }

  Future<List<DriveBackup>> listDriveBackups() async {
    final state = await status();
    final id = state['driveAccountId'] as String?;
    if (state['provider'] != 'drive' || id == null) return [];
    return drive.list(await DriveAccount.shared.token(id, interactive: true));
  }

  Future<Map<String, dynamic>> readDriveBackup(
    DriveBackup copy,
    String recovery,
  ) async {
    final state = await status();
    final id = state['driveAccountId'] as String?;
    if (state['provider'] != 'drive' || id == null) {
      throw const DriveBackupException('authorization-required');
    }
    final bytes = await drive.download(
      copy,
      await DriveAccount.shared.token(id, interactive: true),
    );
    return BackupCodec.decrypt(bytes, recovery);
  }

  Future<void> retryPending() async {
    if ((await status())['automatic'] != true) return;
    try {
      await channel.invokeMethod<void>('publish', false);
    } finally {
      await status();
    }
  }

  Future<bool> chooseFolder() async =>
      await channel.invokeMethod<bool>('chooseFolder') ?? false;
  Future<void> setAutomatic(bool enabled) =>
      channel.invokeMethod<void>('setAutomatic', enabled);

  Future<String> recoveryKey() async {
    final stored = await lock.read('personalBackupKey');
    if (stored != null) return stored;
    final key = BackupCodec.newRecoveryKey();
    if (!await lock.write('personalBackupKey', key)) {
      throw StateError('Impossible de protéger le code de récupération');
    }
    return key;
  }

  Future<void> stage(Map<String, dynamic> snapshot) {
    final captured = jsonDecode(jsonEncode(snapshot)) as Map<String, dynamic>;
    final pending = _staging.catchError((Object _) {}).then((_) async {
      if ((await status())['automatic'] != true) return;
      try {
        await _stage(captured);
      } catch (_) {
        try {
          await channel.invokeMethod<void>('recordFailure');
          await status();
        } catch (_) {
          /* The original failure stays observable. */
        }
        rethrow;
      }
      await status();
    });
    _staging = pending;
    return pending;
  }

  Future<void> _stage(Map<String, dynamic> snapshot) async {
    final key = await recoveryKey();
    final bytes = await BackupCodec.encrypt(snapshot, key);
    await channel.invokeMethod<void>('stage', {
      'bytes': bytes,
      'fingerprint': BackupCodec.fingerprint({
        'snapshot': snapshot,
        'recoveryKey': key,
      }),
    });
  }

  Future<void> save(Map<String, dynamic> snapshot) async {
    await _staging.catchError((Object _) {});
    await _stage(snapshot);
    final state = await status();
    try {
      if (state['provider'] == 'drive') {
        final token = await DriveAccount.shared.token(
          state['driveAccountId'] as String,
          interactive: true,
        );
        await channel.invokeMethod<void>('publish', {
          'force': true,
          'accessToken': token,
        });
      } else {
        await channel.invokeMethod<void>('publish', true);
      }
    } finally {
      await status();
    }
  }

  void dispose() {
    drive.close();
    health.dispose();
  }

  Future<bool> export(Map<String, dynamic> snapshot) async {
    final bytes = await BackupCodec.encrypt(snapshot, await recoveryKey());
    return await channel.invokeMethod<bool>('export', bytes) ?? false;
  }

  Future<Map<String, dynamic>?> readBackup(String recovery) async {
    final bytes = await channel.invokeMethod<Uint8List>('import');
    if (bytes == null) return null;
    final result = await BackupCodec.decrypt(bytes, recovery);
    return result;
  }

  Future<void> restoreVerified(
    Map<String, dynamic> snapshot,
    String recovery,
    Future<void> Function(Map<String, dynamic>) apply,
  ) async {
    final previous = await lock.read('personalBackupKey');
    if (!await lock.write(
      'personalBackupKey',
      recovery.replaceAll(RegExp(r'\s'), ''),
    )) {
      throw StateError('Impossible de protéger le code de récupération');
    }
    try {
      await apply(snapshot);
    } catch (_) {
      await lock.write('personalBackupKey', previous);
      rethrow;
    }
  }
}
