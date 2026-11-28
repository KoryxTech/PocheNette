import 'dart:convert';

import 'package:http/http.dart' as http;

import '../region/world_catalog.dart';

/// Exact positive ratio, independent of binary floating-point rounding.
class ExchangeRate {
  const ExchangeRate(this.numerator, this.denominator);
  final BigInt numerator;
  final BigInt denominator;

  factory ExchangeRate.parse(String input) {
    if (input.length > 80) {
      throw const FormatException('Taux de change invalide');
    }
    final match = RegExp(
      r'^(\d+)(?:\.(\d+))?(?:[eE]([+-]?\d+))?$',
    ).firstMatch(input.trim().replaceAll(',', '.'));
    if (match == null) throw const FormatException('Taux de change invalide');
    final fraction = match[2] ?? '';
    final exponent = int.parse(match[3] ?? '0') - fraction.length;
    if (exponent.abs() > 24) {
      throw const FormatException('Taux de change invalide');
    }
    var numerator = BigInt.parse('${match[1]}$fraction');
    var denominator = BigInt.one;
    if (exponent >= 0) {
      numerator *= BigInt.from(10).pow(exponent);
    } else {
      denominator = BigInt.from(10).pow(-exponent);
    }
    if (numerator <= BigInt.zero) {
      throw const FormatException('Taux de change invalide');
    }
    return ExchangeRate(numerator, denominator);
  }

  ExchangeRate operator /(ExchangeRate other) => ExchangeRate(
    numerator * other.denominator,
    denominator * other.numerator,
  );

  int convert(int amount, int sourceScale, int targetScale) {
    final signed = BigInt.from(amount) * numerator * BigInt.from(targetScale);
    final divisor = denominator * BigInt.from(sourceScale);
    final rounded =
        (signed.abs() * BigInt.two + divisor) ~/ (divisor * BigInt.two);
    if (rounded > BigInt.from(9007199254740991)) {
      throw const FormatException('Montant trop élevé');
    }
    return (signed.isNegative ? -rounded : rounded).toInt();
  }

  String get decimal =>
      (numerator.toDouble() / denominator.toDouble()).toStringAsPrecision(12);
  Map<String, String> toJson() => {
    'n': numerator.toString(),
    'd': denominator.toString(),
  };
  factory ExchangeRate.fromJson(Map<String, dynamic> value) {
    if ((value['n'] as String).length > 80 ||
        (value['d'] as String).length > 80) {
      throw const FormatException('Taux de change invalide');
    }
    final n = BigInt.parse(value['n'] as String);
    final d = BigInt.parse(value['d'] as String);
    if (n <= BigInt.zero || d <= BigInt.zero) {
      throw const FormatException('Taux de change invalide');
    }
    return ExchangeRate(n, d);
  }
}

class ExchangeRates {
  ExchangeRates(this.anchor) {
    rates[anchor] = ExchangeRate(BigInt.one, BigInt.one);
  }
  final String anchor;
  final Map<String, ExchangeRate> rates = {};
  final Map<String, String> dates = {};
  final Map<String, String> sources = {};
  // Market USD per token, stored independently of the fiat anchor.
  final Map<String, ExchangeRate> cryptoUsd = {};
  bool isCrypto(String code) => code == 'USDT' || code == 'USDC';

  ExchangeRate? _unitsPerAnchor(String code) {
    if (!isCrypto(code) || sources[code] == 'manual') return rates[code];
    final usd = rates['USD'];
    final price = cryptoUsd[code];
    return usd == null || price == null ? null : usd / price;
  }

  ExchangeRate? between(String from, String to) {
    if (from == to) return ExchangeRate(BigInt.one, BigInt.one);
    final source = _unitsPerAnchor(from);
    final target = _unitsPerAnchor(to);
    if (source == null || target == null) return null;
    return target / source;
  }

  int? convert(int minorUnits, String from, String to) {
    if (minorUnits == 0) return 0;
    final rate = between(from, to);
    if (rate == null) return null;
    final world = WorldCatalog.instance;
    return rate.convert(
      minorUnits,
      world.currency(from).scale,
      world.currency(to).scale,
    );
  }

  void setManual(String currency, String unitsPerAnchor) {
    rates[currency] = ExchangeRate.parse(unitsPerAnchor);
    dates[currency] = DateTime.now().toUtc().toIso8601String().substring(0, 10);
    sources[currency] = 'manual';
  }

  void setManualRelative(String token, String reporting, String unitsPerToken) {
    final target = _unitsPerAnchor(reporting);
    if (target == null) throw const FormatException('Taux de change invalide');
    rates[token] = target / ExchangeRate.parse(unitsPerToken);
    dates[token] = DateTime.now().toUtc().toIso8601String();
    sources[token] = 'manual';
  }

  Future<void> refresh({http.Client? client}) async {
    final connection = client ?? http.Client();
    try {
      final response = await connection
          .get(Uri.https('api.frankfurter.dev', '/v2/rates', {'base': anchor}))
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw const FormatException('Impossible de charger les taux de change');
      }
      final body = jsonDecode(response.body);
      if (body is! List || body.isEmpty) {
        throw const FormatException('Réponse de change invalide');
      }
      final next = <String, ExchangeRate>{};
      final nextDates = <String, String>{};
      final supported = WorldCatalog.instance.currencies
          .map((currency) => currency.code)
          .toSet();
      for (final raw in body) {
        final row = Map<String, dynamic>.from(raw as Map);
        final quote = row['quote'] as String;
        if (row['base'] != anchor ||
            !supported.contains(quote) ||
            quote == anchor) {
          continue;
        }
        final date = row['date'];
        if (date is! String ||
            !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date) ||
            DateTime.tryParse(date)?.toIso8601String().substring(0, 10) !=
                date) {
          throw const FormatException('Date de change invalide');
        }
        next[quote] = ExchangeRate.parse(row['rate'].toString());
        nextDates[quote] = date;
      }
      if (next.isEmpty) {
        throw const FormatException('Réponse de change invalide');
      }
      // A manual quote remains authoritative until explicitly replaced by the user.
      for (final entry in next.entries) {
        if (sources[entry.key] == 'manual') continue;
        rates[entry.key] = entry.value;
        dates[entry.key] = nextDates[entry.key]!;
        sources[entry.key] = 'Frankfurter';
      }
    } finally {
      if (client == null) connection.close();
    }
  }

  Future<void> refreshCrypto({http.Client? client}) async {
    final connection = client ?? http.Client();
    try {
      final response = await connection
          .get(
            Uri.https('api.coingecko.com', '/api/v3/simple/price', {
              'ids': 'tether,usd-coin',
              'vs_currencies': 'usd',
              'include_last_updated_at': 'true',
            }),
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw const FormatException('Impossible de charger les taux de change');
      }
      final body = jsonDecode(response.body) as Map;
      final next = <String, ExchangeRate>{};
      final updated = <String, String>{};
      for (final asset in {'USDT': 'tether', 'USDC': 'usd-coin'}.entries) {
        final row = body[asset.value];
        if (row is! Map ||
            row['last_updated_at'] is! int ||
            row['usd'] is! num) {
          throw const FormatException('Réponse de change invalide');
        }
        final stamp = row['last_updated_at'] as int;
        final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        if (stamp < 946684800 || stamp > now + 300) {
          throw const FormatException('Date de change invalide');
        }
        next[asset.key] = ExchangeRate.parse(row['usd'].toString());
        updated[asset.key] = DateTime.fromMillisecondsSinceEpoch(
          stamp * 1000,
          isUtc: true,
        ).toIso8601String();
      }
      for (final code in next.keys) {
        if (sources[code] == 'manual') continue;
        cryptoUsd[code] = next[code]!;
        dates[code] = updated[code]!;
        sources[code] = 'CoinGecko';
      }
    } finally {
      if (client == null) connection.close();
    }
  }

  Map<String, dynamic> toJson() => {
    'anchor': anchor,
    'rates': rates.map((code, rate) => MapEntry(code, rate.toJson())),
    'dates': dates,
    'sources': sources,
    'cryptoUsd': cryptoUsd.map((code, price) => MapEntry(code, price.toJson())),
  };
  factory ExchangeRates.fromJson(Map<String, dynamic>? raw, String fallback) {
    if (raw == null) return ExchangeRates(fallback);
    final result = ExchangeRates(raw['anchor'] as String);
    for (final entry in (raw['rates'] as Map).entries) {
      result.rates[entry.key as String] = ExchangeRate.fromJson(
        Map<String, dynamic>.from(entry.value as Map),
      );
    }
    for (final entry in (raw['cryptoUsd'] as Map? ?? {}).entries) {
      if (result.isCrypto(entry.key as String)) {
        result.cryptoUsd[entry.key as String] = ExchangeRate.fromJson(
          Map<String, dynamic>.from(entry.value as Map),
        );
      }
    }
    result.rates[result.anchor] = ExchangeRate(BigInt.one, BigInt.one);
    result.dates.addAll(Map<String, String>.from(raw['dates'] as Map? ?? {}));
    result.sources.addAll(
      Map<String, String>.from(raw['sources'] as Map? ?? {}),
    );
    return result;
  }
}
