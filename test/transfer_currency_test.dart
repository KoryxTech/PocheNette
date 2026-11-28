import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pochenette/features/transfer/data/transfer_client.dart';
import 'package:pochenette/features/transfer/data/transfer_crypto.dart';
import 'package:pochenette/features/transfer/data/transfer_host.dart';
import 'package:pochenette/features/transfer/domain/transfer_bundle.dart';

void main() {
  test(
    'Crypto export refuses older transfer protocols before sending financial data',
    () async {
      final host = TransferHost();
      addTearDown(host.stop);
      final state = <String, dynamic>{
        'schemaVersion': 4,
        'countryCode': 'CM',
        'currencyCode': 'XAF',
        'wallets': [
          {
            'id': 'crypto',
            'provider': 'USDT',
            'currencyCode': 'USDT',
            'balance': 250123456,
          },
        ],
      };
      final offer = await host.start(
        bundle: TransferBundle(
          version: 1,
          exportedAtMs: 0,
          state: state,
          secure: {},
        ),
      );
      final client = HttpClient();
      addTearDown(() => client.close(force: true));
      for (final version in [1, 2]) {
        final request = await client.getUrl(
          Uri.parse('http://127.0.0.1:${offer.port}/v$version/transfer'),
        );
        request.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer ${offer.token}',
        );
        final response = await request.close();
        expect(response.statusCode, HttpStatus.upgradeRequired);
        expect(
          await response.fold<List<int>>(
            [],
            (bytes, chunk) => bytes..addAll(chunk),
          ),
          isEmpty,
        );
      }
      final restored = await TransferClient().fetch(
        TransferPairing(
          host: '127.0.0.1',
          port: offer.port,
          token: offer.token,
          keyBase64Url: offer.keyBase64Url,
        ),
      );
      expect(restored.state, state);
    },
  );
  for (final version in [1, 2, 3]) {
    test(
      'Transfer client preserves currency using server protocol $version',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        final key = Uint8List(32);
        final currency = version == 1
            ? 'XAF'
            : version == 2
            ? 'EUR'
            : 'USDT';
        final state = <String, dynamic>{
          'wallets': [
            {'balance': 1250},
          ],
          if (version >= 2) 'currencyCode': currency,
        };
        final payload = jsonEncode({
          'v': 1,
          'state': state,
          'secure': <String, String>{},
        });
        final encrypted = TransferCrypto.encryptUtf8(
          base64Encode(gzip.encode(utf8.encode(payload))),
          key,
        );
        final requests = <String>[];
        final serving = server.forEach((request) async {
          requests.add(request.uri.path);
          if (request.uri.path == '/v1/hello') {
            request.response.write(
              jsonEncode({
                'app': 'pochenette',
                if (version >= 2) 'transferVersion': version,
              }),
            );
          } else if (request.uri.path == '/v$version/transfer' &&
              request.headers.value(HttpHeaders.authorizationHeader) ==
                  'Bearer test-token') {
            request.response.add(encrypted);
          } else {
            request.response.statusCode = HttpStatus.notFound;
          }
          await request.response.close();
        });
        final bundle = await TransferClient().fetch(
          TransferPairing(
            host: InternetAddress.loopbackIPv4.address,
            port: server.port,
            token: 'test-token',
            keyBase64Url: TransferCrypto.toBase64Url(key),
          ),
        );
        expect(requests, ['/v1/hello', '/v$version/transfer']);
        expect(bundle.state, state);
        await server.close(force: true);
        await serving;
      },
    );
  }
}
