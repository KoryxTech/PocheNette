import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';

class BackupCodec {
  static const maxBytes = 16 * 1024 * 1024;
  static final _cipher = AesGcm.with256bits();
  static const _native = MethodChannel('pochenette/backup');

  // iOS uses CryptoKit exclusively; the envelope remains compatible with Android.
  static Future<SecretBox> _seal(List<int> clear, SecretKey key) async {
    if (!Platform.isIOS) {
      return _cipher.encrypt(
        clear,
        secretKey: key,
        aad: utf8.encode('pochenette-backup-v1'),
      );
    }
    final box = await _native.invokeMapMethod<String, dynamic>('cryptoSeal', {
      'key': Uint8List.fromList(await key.extractBytes()),
      'clear': Uint8List.fromList(clear),
    });
    if (box == null) throw const FormatException('Chiffrement indisponible');
    return SecretBox(
      box['data'] as Uint8List,
      nonce: box['nonce'] as Uint8List,
      mac: Mac(box['mac'] as Uint8List),
    );
  }

  static Future<List<int>> _open(SecretBox box, SecretKey key) async {
    if (!Platform.isIOS) {
      return _cipher.decrypt(
        box,
        secretKey: key,
        aad: utf8.encode('pochenette-backup-v1'),
      );
    }
    try {
      final clear = await _native.invokeMethod<Uint8List>('cryptoOpen', {
        'key': Uint8List.fromList(await key.extractBytes()),
        'nonce': Uint8List.fromList(box.nonce),
        'mac': Uint8List.fromList(box.mac.bytes),
        'data': Uint8List.fromList(box.cipherText),
      });
      if (clear == null) {
        throw const FormatException('Déchiffrement indisponible');
      }
      return clear;
    } on PlatformException catch (error) {
      if (error.code == 'CRYPTO_AUTH') throw SecretBoxAuthenticationError();
      rethrow;
    }
  }

  static String newRecoveryKey() {
    final random = Random.secure();
    return base64UrlEncode(
      List<int>.generate(32, (_) => random.nextInt(256)),
    ).replaceAll('=', '');
  }

  static SecretKey _key(String recovery) {
    final normalized = recovery.replaceAll(RegExp(r'\s'), '');
    try {
      final bytes = base64Url.decode(base64Url.normalize(normalized));
      if (bytes.length != 32) throw const FormatException();
      return SecretKey(bytes);
    } catch (_) {
      throw const FormatException('Code de récupération invalide');
    }
  }

  static String fingerprint(Map<String, dynamic> snapshot) =>
      sha256.convert(utf8.encode(jsonEncode(snapshot))).toString();

  static Future<Uint8List> encrypt(
    Map<String, dynamic> snapshot,
    String recovery,
  ) async {
    final payload = utf8.encode(
      jsonEncode({'app': 'pochenette', 'snapshot': snapshot}),
    );
    if (payload.length > maxBytes) {
      throw const FormatException('Sauvegarde trop volumineuse');
    }
    final box = await _seal(payload, _key(recovery));
    return Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'app': 'pochenette',
          'version': 1,
          'cipher': 'AES-256-GCM',
          'createdAt': DateTime.now().toUtc().toIso8601String(),
          'nonce': base64Encode(box.nonce),
          'mac': base64Encode(box.mac.bytes),
          'data': base64Encode(box.cipherText),
        }),
      ),
    );
  }

  static Future<Map<String, dynamic>> decrypt(
    Uint8List bytes,
    String recovery,
  ) async {
    if (bytes.length > maxBytes * 2) {
      throw const FormatException('Sauvegarde trop volumineuse');
    }
    final value = jsonDecode(utf8.decode(bytes));
    if (value is! Map ||
        value['app'] != 'pochenette' ||
        value['version'] != 1 ||
        value['cipher'] != 'AES-256-GCM') {
      throw const FormatException('Fichier de sauvegarde incompatible');
    }
    try {
      final nonce = base64Decode(value['nonce'] as String);
      final mac = base64Decode(value['mac'] as String);
      if (nonce.length != 12 || mac.length != 16) {
        throw const FormatException('Sauvegarde endommagée');
      }
      final clear = await _open(
        SecretBox(
          base64Decode(value['data'] as String),
          nonce: nonce,
          mac: Mac(mac),
        ),
        _key(recovery),
      );
      if (clear.length > maxBytes) {
        throw const FormatException('Sauvegarde trop volumineuse');
      }
      final payload = jsonDecode(utf8.decode(clear));
      if (payload is! Map ||
          payload['app'] != 'pochenette' ||
          payload['snapshot'] is! Map) {
        throw const FormatException('Sauvegarde endommagée');
      }
      final snapshot = Map<String, dynamic>.from(payload['snapshot'] as Map);
      validate(snapshot);
      return snapshot;
    } on SecretBoxAuthenticationError {
      throw const FormatException('Code incorrect ou sauvegarde endommagée');
    }
  }

  static void validate(Map<String, dynamic> data) {
    if (data['schemaVersion'] != null && data['schemaVersion'] is! int) {
      throw const FormatException('Version de sauvegarde incompatible');
    }
    final schema = data['schemaVersion'] as int? ?? 1;
    if (schema < 1 || schema > 4) {
      throw const FormatException('Version de sauvegarde incompatible');
    }
    for (final key in ['wallets', 'operations', 'charges', 'goals', 'debts']) {
      if (key == 'debts' && data[key] == null) continue;
      if (data[key] is! List) {
        throw const FormatException('Sauvegarde endommagée');
      }
      for (final item in data[key] as List) {
        if (item is! Map) throw const FormatException('Sauvegarde endommagée');
        for (final field in ['amount', 'balance', 'delta', 'at', 'created']) {
          final value = item[field];
          if (value != null &&
              (value is! int || value.abs() > 9007199254740991)) {
            throw const FormatException('Montant invalide dans la sauvegarde');
          }
        }
        if (key == 'wallets' &&
            (item['id'] is! String ||
                item['provider'] is! String ||
                item['balance'] is! int)) {
          throw const FormatException('Portefeuille invalide');
        }
        if (item['currencyCode'] != null &&
            (item['currencyCode'] is! String ||
                !RegExp(
                  r'^(?:[A-Z]{3}|USDT|USDC)$',
                ).hasMatch(item['currencyCode'] as String))) {
          throw const FormatException('Devise invalide');
        }
        if ((key == 'charges' || key == 'debts') &&
            (item['date'] is! String ||
                DateTime.tryParse(item['date'] as String) == null)) {
          throw const FormatException('Date invalide');
        }
        if ((key == 'charges' || key == 'goals') &&
            (item['name'] is! String || item['amount'] is! int)) {
          throw const FormatException('Montant ou libellé invalide');
        }
        if (key == 'charges' &&
            (item['frequency'] is! String || item['wallet'] is! String)) {
          throw const FormatException('Charge invalide');
        }
        if (key == 'debts' && item['amount'] is! int) {
          throw const FormatException('Dette invalide');
        }
        if (key == 'operations' &&
            (item['wallet'] is! String ||
                item['delta'] is! int ||
                item['at'] is! int)) {
          throw const FormatException('Opération invalide');
        }
        if (key == 'goals' && item['payments'] is! List) {
          throw const FormatException('Objectif invalide');
        }
        if (key == 'goals') {
          for (final payment in item['payments'] as List) {
            if (payment is! Map ||
                payment['amount'] is! int ||
                payment['at'] is! int ||
                (payment['walletAmount'] != null &&
                    payment['walletAmount'] is! int)) {
              throw const FormatException('Versement invalide');
            }
          }
        }
      }
    }
    for (final key in [
      'seen',
      'categories',
      'extraExpenseCategories',
      'extraIncomeCategories',
    ]) {
      if (data[key] != null &&
          (data[key] is! List ||
              (data[key] as List).any((value) => value is! String))) {
        throw const FormatException('Réglages invalides');
      }
    }
    if (data['debts'] != null && data['debts'] is! List) {
      throw const FormatException('Dettes invalides');
    }
    for (final key in [
      'enabled',
      'onboardingDone',
      'regionConfigured',
      'thresholdEnabled',
      'alertsEnabled',
    ]) {
      if (data[key] != null && data[key] is! bool) {
        throw const FormatException('Réglages invalides');
      }
    }
    for (final key in ['currencyCode', 'countryCode', 'localeCode']) {
      if (data[key] != null && data[key] is! String) {
        throw const FormatException('Réglages invalides');
      }
    }
  }
}
