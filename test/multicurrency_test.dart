import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pochenette/main.dart';
import 'package:pochenette/features/region/world_catalog.dart';
import 'package:pochenette/features/currency/exchange_rates.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => WorldCatalog.instance.load());
  testWidgets(
    'Cross-currency transfer preserves sent, received and fee amounts',
    (tester) async {
      tester.view.physicalSize = const Size(430, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final rates = ExchangeRates('EUR')..setManual('USD', '1.1');
      var state = <String, dynamic>{
        'schemaVersion': 3,
        'onboardingDone': true,
        'regionConfigured': true,
        'localeCode': 'fr',
        'countryCode': 'FR',
        'currencyCode': 'EUR',
        'exchangeRates': rates.toJson(),
        'wallets': [
          {
            'id': 'euro',
            'provider': 'Espèces',
            'balance': 10000,
            'currencyCode': 'EUR',
            'at': 0,
            'created': 0,
          },
          {
            'id': 'dollar',
            'provider': 'Autre portefeuille',
            'bank': 'Dollar',
            'balance': 0,
            'currencyCode': 'USD',
            'at': 0,
            'created': 0,
          },
        ],
        'operations': [],
        'charges': [],
        'goals': [],
        'debts': [],
      };
      const channel = MethodChannel('pochenette/local');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        if (call.method == 'load') return jsonEncode(state);
        if (call.method == 'save') {
          state = jsonDecode(call.arguments as String) as Map<String, dynamic>;
        }
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      await tester.pumpWidget(const PocheNette());
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Transfert'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(0), '10,00');
      await tester.enterText(find.byType(TextFormField).at(2), '0,50');
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), '10,80');
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      final ops = state['operations'] as List;
      expect(ops.map((op) => op['delta']).toList(), [-1000, 1080, -50]);
      expect(ops.map((op) => op['currencyCode']).toList(), [
        'EUR',
        'USD',
        'EUR',
      ]);
      expect(ops[0]['receivedAmount'], 1080);
      expect(ops[1]['sentAmount'], 1000);
      expect((state['wallets'] as List)[0]['balance'], 10000);
      expect(tester.takeException(), isNull);
    },
  );
}
