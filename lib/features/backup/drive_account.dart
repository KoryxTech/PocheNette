import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'drive_backups.dart';

class DriveAccount {
  static final shared = DriveAccount();
  final GoogleSignIn _google = GoogleSignIn.instance;
  Future<void>? _initializing;
  GoogleSignInAccount? _user;
  Map<String, dynamic> _config = {};

  Future<void> initialize() =>
      _initializing ??= _initialize().catchError((Object error) {
        _initializing = null;
        throw error;
      });
  Future<void> _initialize() async {
    _config = Map<String, dynamic>.from(
      jsonDecode(await rootBundle.loadString('assets/config/google_drive.json'))
          as Map,
    );
    if ((_config['webClientId'] as String? ?? '').isEmpty ||
        (_config['iosClientId'] as String? ?? '').isEmpty) {
      throw const DriveBackupException('not-configured');
    }
    await _google.initialize(
      clientId: defaultTargetPlatform == TargetPlatform.iOS
          ? _config['iosClientId'] as String
          : null,
      serverClientId: _config['webClientId'] as String,
    );
  }

  Future<Map<String, String>?> connect() async {
    await initialize();
    try {
      _user = await _google.authenticate(scopeHint: [DriveBackups.scope]);
      final authorization =
          await _user!.authorizationClient.authorizationForScopes([
            DriveBackups.scope,
          ]) ??
          await _user!.authorizationClient.authorizeScopes([
            DriveBackups.scope,
          ]);
      return {
        'accountId': _user!.id,
        'email': _user!.email,
        'accessToken': authorization.accessToken,
        'iosClientId': _config['iosClientId'] as String,
      };
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }

  Future<String> token(String accountId, {bool interactive = false}) async {
    await initialize();
    _user ??= await _google.attemptLightweightAuthentication();
    if (_user == null || _user!.id != accountId) {
      throw const DriveBackupException('authorization-required');
    }
    var auth = await _user!.authorizationClient.authorizationForScopes([
      DriveBackups.scope,
    ]);
    if (auth == null && interactive) {
      auth = await _user!.authorizationClient.authorizeScopes([
        DriveBackups.scope,
      ]);
    }
    if (auth == null) {
      throw const DriveBackupException('authorization-required');
    }
    return auth.accessToken;
  }

  Future<void> signOut() async {
    await initialize();
    await _google.signOut();
    _user = null;
  }
}
