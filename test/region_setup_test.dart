import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pochenette/main.dart';
import 'package:pochenette/features/region/world_catalog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async => WorldCatalog.instance.load());
  testWidgets(
    'First launch saves country and decimal currency before an empty budget',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.localeTestValue = const Locale('fr', 'US');
      tester.platformDispatcher.localesTestValue = const [Locale('fr', 'US')];
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearLocaleTestValue);
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      Map<String, dynamic>? saved;
      const channel = MethodChannel('pochenette/local');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        if (call.method == 'save') {
          saved = jsonDecode(call.arguments as String) as Map<String, dynamic>;
        }
        if (call.method == 'permission') return false;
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
      expect(find.text('Ton pays et ta devise'), findsOneWidget);
      expect(find.text('États-Unis'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Continuer'));
      await tester.pumpAndSettle();
      expect(saved?['countryCode'], 'US');
      expect(saved?['currencyCode'], 'USD');
      expect(saved?['wallets'], isEmpty);
      await tester.tap(find.text('Passer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Poches'));
      await tester.pumpAndSettle();
      expect(find.text('Aucun portefeuille'), findsOneWidget);
      await tester.tap(find.text('Ajouter un portefeuille'));
      await tester.pumpAndSettle();
      expect(find.text('Orange Money'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Espèces'),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Espèces'));
      await tester.pumpAndSettle();
      expect(find.text('Solde initial en USD'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), '12,50');
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      final wallets = saved!['wallets'] as List;
      expect(wallets.single['balance'], 1250);
      expect(wallets.single['currencyCode'], 'USD');
      expect(wallets.single['countryCode'], 'US');
      expect(find.text('12,50 USD'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );
}
