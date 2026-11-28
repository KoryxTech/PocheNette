import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pochenette/main.dart';
import 'package:pochenette/features/backup/backup_codec.dart';
import 'package:pochenette/features/currency/exchange_rates.dart';
import 'package:pochenette/features/currency/crypto_wallets.dart';
import 'package:pochenette/features/region/world_catalog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => WorldCatalog.instance.load());

  test(
    'USDT and USDC tracking is available in all 249 countries, independently of fiat currency',
    () {
      final world = WorldCatalog.instance;
      for (final country in world.countries) {
        expect(
          world.providersFor(country.code, banks: false).map((p) => p.name),
          contains(FinancialProvider.cryptoName),
        );
        expect(
          world
              .providerNamed(
                FinancialProvider.cryptoName,
                countryCode: country.code,
              )
              ?.assetCodes,
          ['USDT', 'USDC'],
        );
      }
      expect(world.currencies.any((c) => c.isCrypto), isFalse);
      expect(world.walletCurrenciesFor('CM'), ['XAF', 'USDT', 'USDC']);
      expect(world.walletCurrenciesFor('FR'), ['EUR', 'USDT', 'USDC']);
      expect(world.walletCurrenciesFor('PA'), ['PAB', 'USD', 'USDT', 'USDC']);
      expect(world.walletCurrenciesFor('AQ'), ['USD', 'USDT', 'USDC']);
      for (final code in ['USDT', 'USDC']) {
        final token = world.currency(code);
        expect(token.parse('250,123456', 'fr'), 250123456);
        expect(token.parse('0.000001', 'en'), 1);
        expect(token.parse('0.0000001', 'en'), isNull);
        expect(token.format(250000000, 'fr'), '250,00 $code');
        expect(token.format(250123456, 'fr'), '250,123456 $code');
      }
    },
  );

  test(
    'Market prices include deviations from USD parity, survive offline and fiat refresh, and respect manual quotes',
    () async {
      final rates = ExchangeRates('XAF')
        ..setManual('USD', '0.001666666666666666666666');
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final client = MockClient((request) async {
        expect(request.url.host, 'api.coingecko.com');
        expect(request.url.queryParameters['ids'], 'tether,usd-coin');
        return http.Response(
          jsonEncode({
            'tether': {'usd': 0.99, 'last_updated_at': now},
            'usd-coin': {'usd': 1.01, 'last_updated_at': now},
          }),
          200,
        );
      });
      await rates.refreshCrypto(client: client);
      expect(rates.convert(250000000, 'USDT', 'XAF'), 148500);
      expect(rates.convert(250000000, 'USDC', 'XAF'), 151500);
      expect(rates.convert(1000000, 'USDT', 'USDC'), 980198);
      final restored = ExchangeRates.fromJson(rates.toJson(), 'XAF');
      expect(restored.convert(250000000, 'USDT', 'XAF'), 148500);
      restored.setManual('USD', '0.002');
      expect(restored.convert(250000000, 'USDT', 'XAF'), 123750);
      restored.setManualRelative('USDT', 'XAF', '610');
      await restored.refreshCrypto(client: client);
      expect(restored.convert(250000000, 'USDT', 'XAF'), 152500);
      expect(restored.sources['USDT'], 'manual');
      await expectLater(
        restored.refreshCrypto(
          client: MockClient((_) async => http.Response('offline', 503)),
        ),
        throwsFormatException,
      );
      expect(restored.convert(250000000, 'USDT', 'XAF'), 152500);
    },
  );

  test(
    'Missing or invalid token prices never become an assumed dollar peg',
    () async {
      final rates = ExchangeRates('USD');
      expect(rates.convert(1000000, 'USDT', 'USD'), isNull);
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      await expectLater(
        rates.refreshCrypto(
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'tether': {'usd': 1, 'last_updated_at': now},
                'usd-coin': {'usd': -1, 'last_updated_at': now},
              }),
              200,
            ),
          ),
        ),
        throwsFormatException,
      );
      expect(rates.cryptoUsd, isEmpty);
    },
  );

  test(
    'Encrypted backups preserve six-decimal quantities in schema four',
    () async {
      final state = <String, dynamic>{
        'schemaVersion': 4,
        'countryCode': 'CM',
        'currencyCode': 'XAF',
        'wallets': [
          {
            'id': 'token',
            'provider': 'USDT',
            'currencyCode': 'USDT',
            'balance': 250123456,
          },
        ],
        'operations': [],
        'charges': [],
        'debts': [],
        'goals': [],
      };
      final key = BackupCodec.newRecoveryKey();
      expect(
        await BackupCodec.decrypt(await BackupCodec.encrypt(state, key), key),
        state,
      );
    },
  );

  test(
    'Legacy crypto accounts retain IDs, native amounts and charge links without merging balances',
    () {
      final wallets = <Map<String, dynamic>>[
        {
          'id': 'usdt-id',
          'provider': 'USDT',
          'providerId': 'crypto-usdt',
          'currencyCode': 'USDT',
          'balance': 250123456,
        },
        {
          'id': 'usdc-id',
          'provider': 'USDC',
          'providerId': 'crypto-usdc',
          'currencyCode': 'USDC',
          'balance': 1000000,
        },
      ];
      final charges = <Map<String, dynamic>>[
        {'wallet': 'USDT'},
        {'wallet': 'USDC'},
      ];
      normalizeCryptoWallets(wallets, charges);
      expect(wallets.map((wallet) => wallet['id']), ['usdt-id', 'usdc-id']);
      expect(wallets.map((wallet) => wallet['balance']), [250123456, 1000000]);
      expect(
        wallets.every(
          (wallet) =>
              wallet['provider'] == FinancialProvider.cryptoName &&
              wallet['providerId'] == 'crypto',
        ),
        isTrue,
      );
      expect(charges[0]['wallet'], '${FinancialProvider.cryptoName} · USDT');
      expect(charges[1]['wallet'], '${FinancialProvider.cryptoName} · USDC');
      final before = jsonEncode([wallets, charges]);
      normalizeCryptoWallets(wallets, charges);
      expect(jsonEncode([wallets, charges]), before);
      final single = <Map<String, dynamic>>[
        {
          'id': 'one',
          'provider': 'USDT',
          'currencyCode': 'USDT',
          'balance': 123,
        },
      ];
      final due = <Map<String, dynamic>>[
        {'wallet': 'USDT'},
      ];
      normalizeCryptoWallets(single, due);
      expect(single.single['provider'], FinancialProvider.cryptoName);
      expect(single.single.containsKey('bank'), isFalse);
      expect(due.single['wallet'], FinancialProvider.cryptoName);
    },
  );
  for (final token in ['USDT', 'USDC']) {
    testWidgets(
      'Creating the shared crypto wallet with $token keeps one asset and estimates local value',
      (tester) async {
        tester.view.physicalSize = const Size(430, 1100);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final rates = ExchangeRates('XAF')
          ..setManualRelative('USDT', 'XAF', '600')
          ..setManualRelative('USDC', 'XAF', '600');
        var state = <String, dynamic>{
          'schemaVersion': 3,
          'onboardingDone': true,
          'regionConfigured': true,
          'localeCode': 'fr',
          'countryCode': 'CM',
          'currencyCode': 'XAF',
          'exchangeRates': rates.toJson(),
          'wallets': [],
          'operations': [],
          'charges': [],
          'debts': [],
          'goals': [],
        };
        const channel = MethodChannel('pochenette/local');
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          (call) async {
            if (call.method == 'load') return jsonEncode(state);
            if (call.method == 'save') {
              state =
                  jsonDecode(call.arguments as String) as Map<String, dynamic>;
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            channel,
            null,
          ),
        );
        await tester.pumpWidget(const PocheNette());
        await tester.pumpAndSettle();
        await tester.tap(find.text('Poches'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ajouter un portefeuille'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text(FinancialProvider.cryptoName),
          150,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text('USDT'), findsNothing);
        expect(find.text('USDC'), findsNothing);
        await tester.tap(find.text(FinancialProvider.cryptoName));
        await tester.pumpAndSettle();
        if (token == 'USDC') {
          await tester.tap(find.byType(DropdownButtonFormField<String>));
          await tester.pumpAndSettle();
          await tester.tap(find.text('USDC'));
          await tester.pumpAndSettle();
        }
        expect(find.text('Solde initial en $token'), findsOneWidget);
        await tester.enterText(find.byType(TextFormField), '250,123456');
        await tester.tap(find.text('Enregistrer'));
        await tester.pumpAndSettle();
        final wallets = state['wallets'] as List;
        expect(wallets, hasLength(1));
        expect(wallets[0]['provider'], FinancialProvider.cryptoName);
        expect(wallets[0]['currencyCode'], token);
        expect(wallets[0]['balance'], 250123456);
        expect(state['schemaVersion'], 4);
        expect(find.text('250,123456 $token\n≈ 150 074 FCFA'), findsOneWidget);
        expect(find.text('≈ 150 074 FCFA'), findsOneWidget);
        await tester.tap(find.text('Ajouter un portefeuille'));
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text(FinancialProvider.cryptoName),
          ),
          findsNothing,
        );
        Navigator.of(tester.element(find.byType(BottomSheet))).pop();
        await tester.pumpAndSettle();
        await tester.tap(find.text(FinancialProvider.cryptoName));
        await tester.pumpAndSettle();
        expect(find.text('250,123456 $token'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text('≈ 150 074 FCFA'),
          ),
          findsOneWidget,
        );
        expect(find.textContaining('1 $token ≈ 600 FCFA'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets(
    'Wallet creation lists only local currencies and crypto; compact menu opens flagged language choices',
    (tester) async {
      tester.view.physicalSize = const Size(430, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var state = <String, dynamic>{
        'schemaVersion': 3,
        'onboardingDone': true,
        'regionConfigured': true,
        'localeCode': 'fr',
        'countryCode': 'JP',
        'currencyCode': 'EUR',
        'wallets': [],
        'operations': [],
        'charges': [],
        'debts': [],
        'goals': [],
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
      await tester.tap(find.text('Poches'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ajouter un portefeuille'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Espèces'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Espèces'));
      await tester.pumpAndSettle();
      final dropdown = tester.widget<DropdownButtonFormField<String>>(
        find.byType(DropdownButtonFormField<String>),
      );
      expect(dropdown.initialValue, 'JPY');
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      expect(find.text('USDT'), findsOneWidget);
      expect(find.text('USDC'), findsOneWidget);
      expect(find.text('EUR'), findsNothing);
      expect(find.text('USD'), findsNothing);
      await tester.tap(find.text('USDC'));
      await tester.pumpAndSettle();
      expect(find.text('Solde initial en USDC'), findsOneWidget);
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Menu'));
      await tester.pumpAndSettle();
      expect(find.text('Langue · 🇫🇷 Français'), findsOneWidget);
      expect(find.text('English'), findsNothing);
      await tester.tap(find.text('Langue · 🇫🇷 Français'));
      await tester.pumpAndSettle();
      for (final flag in ['🇫🇷', '🇬🇧', '🇪🇸', '🇵🇹', '🇸🇦', '🇹🇿']) {
        expect(find.text(flag), findsOneWidget);
      }
      await tester.tap(find.text('Español'));
      await tester.pumpAndSettle();
      expect(state['localeCode'], 'es');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
