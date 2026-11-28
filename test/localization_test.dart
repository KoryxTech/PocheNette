import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pochenette/l10n/l10n.dart';
import 'package:pochenette/features/region/world_catalog.dart';
import 'package:pochenette/features/region/region_setup.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await WorldCatalog.instance.load();
    for (final locale in L10n.supported) {
      await const L10nDelegate().load(locale);
    }
  });
  test(
    'Every language has all English keys and preserves template placeholders',
    () async {
      final english =
          jsonDecode(await rootBundle.loadString('assets/l10n/en.json')) as Map;
      final placeholders = RegExp(r'\{[a-zA-Z]+\}');
      for (final language in ['es', 'pt', 'ar', 'sw']) {
        final translated = L10n.translations[language]!;
        expect(translated.keys.toSet(), english.keys.toSet(), reason: language);
        for (final entry in english.entries) {
          expect(
            translated[entry.key]!.trim(),
            isNotEmpty,
            reason: '$language ${entry.key}',
          );
          expect(
            placeholders
                .allMatches(translated[entry.key]!)
                .map((m) => m[0])
                .toSet(),
            placeholders
                .allMatches(entry.value as String)
                .map((m) => m[0])
                .toSet(),
            reason: '$language ${entry.key}',
          );
        }
        expect(WorldCatalog.instance.country('CM').names[language], isNotEmpty);
      }
    },
  );
  testWidgets('Arabic onboarding uses RTL and offers all six languages', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: L10n.supported,
        localizationsDelegates: const [
          L10nDelegate(),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: RegionSetupScreen(
          countryCode: 'CM',
          currencyCode: 'XAF',
          onDone: (_, _, _) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    final setup = find.byType(RegionSetupScreen);
    expect(Directionality.of(tester.element(setup)), TextDirection.rtl);
    expect(L10n.supported.length, 6);
    expect(find.text('🇸🇦 العربية'), findsOneWidget);
    expect(const CurrencyProfile('EUR', 2).parse('١٢٫٥٠', 'ar'), 1250);
    expect(tester.takeException(), isNull);
  });
}
