import 'dart:typed_data';

import 'package:tarsier_websocket_client/tarsier_websocket_client.dart';
import 'package:test/test.dart';

import 'support/helpers.dart';

void main() {
  group('PusherOptions.uri', () {
    test('defaults to the Pusher host over wss', () {
      final uri = const PusherOptions(key: 'k').uri;
      expect(uri.scheme, 'wss');
      expect(uri.host, 'ws.pusher.com');
      expect(uri.port, 443);
      expect(uri.path, '/app/k');
      expect(uri.queryParameters['protocol'], '7');
      expect(uri.queryParameters['version'], packageVersion);
    });

    test('uses the cluster host', () {
      final uri = const PusherOptions(key: 'k', cluster: 'eu').uri;
      expect(uri.host, 'ws-eu.pusher.com');
    });

    test('builds a ws uri from a bare host and wsPort', () {
      final uri = const PusherOptions(
        key: 'k',
        host: '127.0.0.1',
        wsPort: 6001,
        encrypted: false,
      ).uri;
      expect(uri.toString(), startsWith('ws://127.0.0.1:6001/app/k?'));
    });

    test('keeps the port of a host:port value', () {
      final uri = const PusherOptions(
        key: 'k',
        host: 'localhost:8080',
        wsPort: 6001,
        encrypted: false,
      ).uri;
      expect(uri.host, 'localhost');
      expect(uri.port, 8080);
    });

    test('uses wssPort when encrypted', () {
      final uri = const PusherOptions(
        key: 'k',
        host: 'example.com',
        wssPort: 6002,
      ).uri;
      expect(uri.scheme, 'wss');
      expect(uri.port, 6002);
    });

    test('honours the scheme, path and query of a full URL', () {
      final uri = const PusherOptions(
        key: 'k',
        host: 'https://example.com/ws/?token=abc',
        encrypted: false,
      ).uri;
      expect(uri.scheme, 'wss');
      expect(uri.port, 443);
      expect(uri.path, '/ws/app/k');
      expect(uri.queryParameters['token'], 'abc');
      expect(uri.queryParameters['protocol'], '7');
    });

    test('maps http to ws', () {
      final uri = const PusherOptions(key: 'k', host: 'http://example.com').uri;
      expect(uri.scheme, 'ws');
      expect(uri.port, 80);
    });

    test('merges custom parameters over the defaults', () {
      final uri = const PusherOptions(
        key: 'k',
        parameters: {'client': 'custom', 'extra': '1'},
      ).uri;
      expect(uri.queryParameters['client'], 'custom');
      expect(uri.queryParameters['extra'], '1');
      expect(uri.queryParameters['protocol'], '7');
    });
  });

  group('PusherOptions.log', () {
    test('does not throw for values that are not JSON encodable', () {
      const options = PusherOptions(key: 'k', enableLogging: true);
      expect(
        () => options.log(
          'TEST',
          data: {'state': const Connected(), 'error': Exception('x')},
          message: Object(),
        ),
        returnsNormally,
      );
    });
  });

  group('PusherAuthOptions', () {
    test('redacts header values in toString', () {
      const auth = PusherAuthOptions(
        'https://example.com/auth',
        headers: {'Authorization': 'Bearer secret-token'},
      );
      expect(auth.toString(), isNot(contains('secret-token')));
      expect(auth.toString(), contains('Authorization'));
    });
  });

  group('decryption', () {
    final secret = Uint8List.fromList(List<int>.generate(32, (i) => i));
    const options = PusherOptions(key: 'k');

    test('decrypts a secretbox payload', () {
      final payload = encryptPayload(secret, {'message': 'hello'});
      expect(
        options.decryptChannelData(secret, payload),
        {'message': 'hello'},
      );
    });

    test('throws on missing fields', () {
      expect(
        () => options.decryptChannelData(secret, {'nonce': 'x'}),
        throwsFormatException,
      );
    });

    test('uses the custom decryption handler', () {
      final custom = PusherOptions(
        key: 'k',
        channelDecryption: (secret, data) => {'custom': data['value']},
      );
      expect(custom.decryptChannelData(secret, {'value': 1}), {'custom': 1});
    });
  });
}
