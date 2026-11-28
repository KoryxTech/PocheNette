import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

class CountryProfile {
  const CountryProfile({
    required this.code,
    required this.names,
    required this.currencies,
  });
  final String code;
  final Map<String, String> names;
  final List<String> currencies;
  String name(String language) => names[language] ?? names['en']!;
  String get flag =>
      String.fromCharCodes(code.codeUnits.map((unit) => unit + 127397));
}

class CurrencyProfile {
  const CurrencyProfile(this.code, this.digits);
  final String code;
  final int digits;
  static const stablecoins = [
    CurrencyProfile('USDT', 6),
    CurrencyProfile('USDC', 6),
  ];
  bool get isCrypto => code == 'USDT' || code == 'USDC';
  int get scale => pow(10, digits).toInt();
  String get label => code == 'XAF' || code == 'XOF' ? 'FCFA' : code;

  String format(int minorUnits, String locale) {
    final formatter = NumberFormat.decimalPattern(locale);
    final whole = formatter
        .format(minorUnits.abs() ~/ scale)
        .replaceAll(RegExp(r'[\u00a0\u202f]'), ' ');
    var decimals = (minorUnits.abs() % scale).toString().padLeft(digits, '0');
    if (isCrypto) {
      decimals = decimals.replaceFirst(RegExp(r'0+$'), '').padRight(2, '0');
    }
    final fraction = digits == 0
        ? ''
        : '${formatter.symbols.DECIMAL_SEP}$decimals';
    return '${minorUnits < 0 ? '−' : ''}$whole$fraction $label';
  }

  String input(int minorUnits, String locale) {
    final separator = NumberFormat.decimalPattern(locale).symbols.DECIMAL_SEP;
    final fraction = digits == 0
        ? ''
        : '$separator${(minorUnits.abs() % scale).toString().padLeft(digits, '0')}';
    return '${minorUnits < 0 ? '-' : ''}${minorUnits.abs() ~/ scale}$fraction';
  }

  int? parse(String text, String locale) {
    final symbols = NumberFormat.decimalPattern(locale).symbols;
    final ascii = String.fromCharCodes(
      text.runes.map(
        (rune) => rune >= 0x660 && rune <= 0x669
            ? rune - 0x660 + 48
            : rune >= 0x6f0 && rune <= 0x6f9
            ? rune - 0x6f0 + 48
            : rune,
      ),
    );
    var normalized = ascii
        .trim()
        .replaceAll(RegExp(r'[\s\u00a0\u202f\u200e\u200f\u061c]'), '')
        .replaceAll('−', '-');
    if (locale.startsWith('ar')) {
      normalized = normalized
          .replaceAll('٫', symbols.DECIMAL_SEP)
          .replaceAll('٬', symbols.GROUP_SEP);
    }
    if (symbols.GROUP_SEP.trim().isNotEmpty) {
      final groups = normalized.split(symbols.GROUP_SEP);
      // Only accept properly grouped input, never silently discard a decimal.
      if (groups.length > 1) {
        final integer = normalized.split(symbols.DECIMAL_SEP).first;
        final integerGroups = integer.split(symbols.GROUP_SEP);
        if (integerGroups.length < 2 ||
            integerGroups.skip(1).any((part) => part.length != 3)) {
          return null;
        }
        normalized = normalized.replaceAll(symbols.GROUP_SEP, '');
      }
    }
    normalized = normalized.replaceAll(symbols.DECIMAL_SEP, '.');
    if (!RegExp(r'^-?\d+(\.\d+)?$').hasMatch(normalized)) return null;
    final parts = normalized.replaceFirst('-', '').split('.');
    final fraction = parts.length == 2 ? parts[1] : '';
    if (fraction.length > digits) return null;
    final whole = int.tryParse(parts.first);
    if (whole == null) return null;
    final amount =
        whole * scale + (int.tryParse(fraction.padRight(digits, '0')) ?? 0);
    // Keep amounts exactly representable on all supported runtimes.
    if (amount > 9007199254740991) return null;
    return normalized.startsWith('-') ? -amount : amount;
  }
}

class FinancialProvider {
  static const cryptoName = 'Crypto (USDT/USDC)';
  FinancialProvider(Map<String, dynamic> row)
    : id = row['id'] as String,
      name = row['name'] as String,
      kind = row['kind'] as String,
      countries = List<String>.from(row['countries'] as List),
      global = row['global'] == true,
      assetCodes = List<String>.from(row['assetCodes'] as List? ?? const []),
      logo = row['logo'] as String?,
      website = row['website'] as String,
      sources = List<String>.from(row['sources'] as List);
  final String id;
  final String name;
  final String kind;
  final List<String> countries;
  final bool global;
  final List<String> assetCodes;
  final String? logo;
  final String website;
  final List<String> sources;
  bool get isBank => kind == 'bank';
}

class WorldCatalog {
  WorldCatalog._();
  static final instance = WorldCatalog._();
  List<CountryProfile> countries = [];
  List<CurrencyProfile> currencies = [];
  List<FinancialProvider> providers = [];
  Iterable<CurrencyProfile> get supportedCurrencies => [
    ...currencies,
    ...CurrencyProfile.stablecoins,
  ];
  Future<void>? _loading;

  Future<void> load() => _loading ??= _load().catchError((Object error) {
    _loading = null;
    throw error;
  });

  Future<void> _load() async {
    final data = await Future.wait(
      ['countries', 'currencies', 'providers'].map((name) async {
        final bytes = await rootBundle.load('assets/catalog/$name.json');
        return jsonDecode(
              utf8.decode(
                bytes.buffer.asUint8List(
                  bytes.offsetInBytes,
                  bytes.lengthInBytes,
                ),
              ),
            )
            as List;
      }),
    );
    countries = data[0].map((raw) {
      final row = raw as Map<String, dynamic>;
      return CountryProfile(
        code: row['code'] as String,
        names: Map<String, String>.from(row['names'] as Map),
        currencies: List<String>.from(row['currencies'] as List),
      );
    }).toList();
    currencies = data[1]
        .map(
          (raw) => CurrencyProfile(raw['code'] as String, raw['digits'] as int),
        )
        .toList();
    providers = data[2]
        .map((raw) => FinancialProvider(raw as Map<String, dynamic>))
        .toList();
  }

  CountryProfile country(String code) => countries.firstWhere(
    (country) => country.code == code,
    orElse: () => countries.firstWhere((country) => country.code == 'CM'),
  );
  CurrencyProfile currency(String code) => supportedCurrencies.firstWhere(
    (currency) => currency.code == code,
    orElse: () => const CurrencyProfile('XAF', 0),
  );
  List<String> walletCurrenciesFor(String countryCode) {
    final local = country(countryCode).currencies;
    return [
      ...(local.isEmpty ? ['USD'] : local),
      ...CurrencyProfile.stablecoins.map((item) => item.code),
    ];
  }

  FinancialProvider? providerNamed(String name, {String? countryCode}) {
    for (final provider in providers) {
      if (provider.name == name &&
          (countryCode == null ||
              provider.global ||
              provider.countries.contains(countryCode))) {
        return provider;
      }
    }
    return null;
  }

  List<FinancialProvider> providersFor(
    String countryCode, {
    required bool banks,
  }) => providers
      .where(
        (provider) =>
            (provider.global || provider.countries.contains(countryCode)) &&
            provider.isBank == banks,
      )
      .toList();
}
