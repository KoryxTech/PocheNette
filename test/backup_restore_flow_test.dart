import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pochenette/features/backup/backup_page.dart';
import 'package:pochenette/features/backup/backup_codec.dart';
import 'package:pochenette/features/backup/drive_backups.dart';
import 'package:pochenette/features/backup/personal_backup.dart';
import 'package:pochenette/l10n/l10n.dart';
import 'package:pochenette/security.dart';

class _DriveFixture extends PersonalBackup {
  _DriveFixture(this.bytes, this.copies, this.decoded)
    : super(AppLock(const MethodChannel('backup-flow/secure')));
  final Uint8List bytes;
  final List<DriveBackup> copies;
  final Map<String, dynamic> decoded;
  @override
  Future<Map<String, dynamic>> status() async => {
    'provider': 'drive',
    'driveEmail': 'test@example.com',
    'driveAccountId': 'test',
    'automatic': false,
  };
  @override
  Future<List<DriveBackup>> listDriveBackups() async => copies;
  @override
  Future<Map<String, dynamic>> readDriveBackup(
    DriveBackup copy,
    String recovery,
  ) async {
    return decoded;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late String recovery;
  late Uint8List bytes;
  late Map<String, dynamic> decoded;
  final empty = <String, dynamic>{
    'wallets': [],
    'operations': [],
    'charges': [],
    'goals': [],
    'debts': [],
  };
  final budget = <String, dynamic>{
    ...empty,
    'schemaVersion': 3,
    'countryCode': 'US',
    'currencyCode': 'USD',
    'wallets': [
      {
        'id': 'cash',
        'provider': 'Espèces',
        'balance': 1250,
        'currencyCode': 'USD',
      },
    ],
  };
  setUpAll(() async {
    recovery = BackupCodec.newRecoveryKey();
    bytes = await BackupCodec.encrypt(budget, recovery);
    decoded = await BackupCodec.decrypt(bytes, recovery);
  });
  for (final source in ['android', 'ios']) {
    testWidgets(
      'Guided recovery of $source backup requires verification and explicit replacement',
      (tester) async {
        tester.view.physicalSize = const Size(430, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        Map<String, dynamic>? restored;
        final copy = DriveBackup(
          id: source,
          createdAt: DateTime.utc(2026, 11, 25, 12),
          size: bytes.length,
          digest: sha256.convert(bytes).toString(),
          platform: source,
        );
        final backup = _DriveFixture(bytes, [copy], decoded);
        addTearDown(backup.dispose);
        final secure = <String, String>{};
        const channel = MethodChannel('backup-flow/secure');
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          (call) async {
            if (call.method == 'secureGet') return secure[call.arguments];
            if (call.method == 'secureSet') {
              final args = call.arguments as Map;
              if (args['value'] == null) {
                secure.remove(args['key']);
              } else {
                secure[args['key'] as String] = args['value'] as String;
              }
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
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('fr'),
            supportedLocales: L10n.supported,
            localizationsDelegates: const [
              L10nDelegate(),
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: BackupPage(
              backup: backup,
              snapshot: () => empty,
              restore: (snapshot) async => restored = snapshot,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Sauvegardes disponibles'), findsOneWidget);
        expect(
          tester.widget<SwitchListTile>(find.byType(SwitchListTile)).onChanged,
          isNull,
        );
        expect(restored, isNull);
        await tester.tap(
          find.byIcon(
            source == 'ios' ? Icons.phone_iphone : Icons.phone_android,
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), recovery);
        await tester.tap(find.text('Continuer'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Remplacer les données actuelles ?'), findsOneWidget);
        expect(
          find.text('1 portefeuilles · 0 opérations · USD'),
          findsOneWidget,
        );
        expect(restored, isNull);
        await tester.tap(find.text('Restaurer'));
        await tester.pumpAndSettle();
        expect(restored, budget);
        expect(secure['personalBackupKey'], recovery);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
