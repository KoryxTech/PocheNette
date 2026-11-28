import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pochenette/features/region/world_catalog.dart';
import 'package:pochenette/features/currency/exchange_rates.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => WorldCatalog.instance.load());
  test(
    'Refreshing keeps manual quotes and leaves cached data usable on failure',
    () async {
      final rates = ExchangeRates('EUR')..setManual('USD', '1.2');
      await rates.refresh(
        client: MockClient(
          (_) async => http.Response(
            '[{"base":"EUR","quote":"USD","rate":1.1,"date":"2026-11-25"},{"base":"EUR","quote":"JPY","rate":160,"date":"2026-11-25"}]',
            200,
          ),
        ),
      );
      expect(rates.convert(100, 'EUR', 'USD'), 120);
      expect(rates.convert(100, 'EUR', 'JPY'), 160);
      expect(rates.dates['JPY'], '2026-11-25');
      await expectLater(
        rates.refresh(
          client: MockClient((_) async => http.Response('offline', 503)),
        ),
        throwsFormatException,
      );
      expect(rates.convert(100, 'EUR', 'JPY'), 160);
    },
  );
  test(
    'Converts native minor units across zero, two and three decimal currencies',
    () {
      expect(ExchangeRate.parse('655.957').convert(100, 100, 1), 656);
      expect(ExchangeRate.parse('0.307').convert(100, 100, 1000), 307);
      expect(ExchangeRate.parse('1').convert(1250, 100, 1000), 12500);
    },
  );
  test('Rounds half away from zero and rejects invalid rates', () {
    expect(ExchangeRate.parse('0.5').convert(1, 1, 1), 1);
    expect(ExchangeRate.parse('0.5').convert(-1, 1, 1), -1);
    for (final invalid in ['0', '-1', 'NaN', '1e999']) {
      expect(() => ExchangeRate.parse(invalid), throwsFormatException);
    }
  });
  test('Serializes exact rates and preserves manual source', () {
    final rates = ExchangeRates('EUR')..setManual('USD', '1.23456789');
    final restored = ExchangeRates.fromJson(rates.toJson(), 'EUR');
    expect(
      restored.between('EUR', 'USD')!.convert(100000000, 100, 100),
      123456789,
    );
    expect(restored.sources['USD'], 'manual');
    expect(restored.between('EUR', 'JPY'), isNull);
  });
}
