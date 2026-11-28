import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pochenette/features/region/world_catalog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Worldwide catalogs have valid country, currency, provider and logo references',
    () async {
      final world = WorldCatalog.instance;
      await world.load();
      final countries = world.countries.map((country) => country.code).toSet();
      final currencies = world.currencies
          .map((currency) => currency.code)
          .toSet();
      expect(countries.length, 249);
      expect(
        countries,
        containsAll(['CM', 'US', 'JP', 'BR', 'AQ', 'CW', 'BG']),
      );
      expect(world.country('CM').currencies, ['XAF']);
      expect(world.country('SN').currencies, ['XOF']);
      expect(world.providerNamed('M-PESA', countryCode: 'TZ')?.id, 'mpesa');
      expect(world.providerNamed('M-PESA', countryCode: 'KE')?.id, 'mpesa-ke');
      expect(world.country('BG').currencies, ['EUR']);
      expect(world.country('CW').currencies, ['XCG']);
      expect(world.country('ZW').currencies, contains('ZWG'));
      expect(world.country('AQ').currencies, isEmpty);
      expect(world.country('PA').currencies, containsAll(['PAB', 'USD']));
      expect(
        world.providers.map((provider) => provider.id).toSet().length,
        world.providers.length,
      );
      for (final country in world.countries) {
        expect(country.names.values.every((name) => name.isNotEmpty), isTrue);
        expect(country.currencies.every(currencies.contains), isTrue);
      }
      for (final provider in world.providers) {
        expect(
          provider.countries.every(countries.contains),
          isTrue,
          reason: provider.id,
        );
        expect(
          provider.sources.every(
            (source) => Uri.parse(source).scheme == 'https',
          ),
          isTrue,
        );
        if (provider.logo != null) {
          expect(
            File('assets/providers/${provider.logo}.png').existsSync(),
            isTrue,
            reason: provider.id,
          );
        }
      }
      expect(
        world.providersFor('CM', banks: true).map((provider) => provider.name),
        contains('Afriland First Bank'),
      );
      expect(
        world.providersFor('US', banks: false).map((provider) => provider.name),
        isNot(contains('Orange Money')),
      );
      expect(
        world.providersFor('IN', banks: false).map((provider) => provider.name),
        contains('PhonePe'),
      );
      final source =
          jsonDecode(File('assets/catalog/provenance.json').readAsStringSync())
              as Map;
      expect(source['sources'], isNotEmpty);
    },
  );

  test(
    'Amounts keep exact minor units across zero, two and three decimal currencies',
    () {
      const xaf = CurrencyProfile('XAF', 0);
      const eur = CurrencyProfile('EUR', 2);
      const kwd = CurrencyProfile('KWD', 3);
      expect(xaf.parse('12 500', 'fr'), 12500);
      expect(xaf.parse('12,50', 'fr'), isNull);
      expect(eur.parse('12,50', 'fr'), 1250);
      expect(eur.parse('1,234.56', 'en'), 123456);
      expect(eur.parse('12.50', 'en'), 1250);
      expect(eur.parse('12.50', 'fr'), 1250);
      expect(eur.parse('12.345', 'en'), isNull);
      expect(eur.parse('1,23', 'en'), isNull);
      expect(kwd.parse('-12.345', 'en'), -12345);
      expect(eur.parse('90071992547409.92', 'en'), isNull);
      expect(eur.format(1250, 'fr'), '12,50 EUR');
      expect(xaf.format(25000, 'fr'), '25 000 FCFA');
      expect(kwd.input(-12345, 'en'), '-12.345');
      for (final currency in [xaf, eur, kwd]) {
        for (final locale in ['fr', 'en', 'es', 'pt', 'ar', 'sw']) {
          for (final amount in [0, 1, -1, 123456, -123456]) {
            expect(
              currency.parse(currency.input(amount, locale), locale),
              amount,
            );
          }
        }
      }
    },
  );
}
