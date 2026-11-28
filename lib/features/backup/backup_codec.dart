import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';

class BackupCodec {
  static const maxBytes = 16 * 1024 * 1024;
  static final _cipher = AesGcm.with256bits();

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
    final box = await _cipher.encrypt(
      payload,
      secretKey: _key(recovery),
      aad: utf8.encode('pochenette-backup-v1'),
    );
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
      final clear = await _cipher.decrypt(
        SecretBox(
          base64Decode(value['data'] as String),
          nonce: nonce,
          mac: Mac(mac),
        ),
        secretKey: _key(recovery),
        aad: utf8.encode('pochenette-backup-v1'),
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
