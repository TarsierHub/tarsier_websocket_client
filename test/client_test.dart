@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:tarsier_websocket_client/tarsier_websocket_client.dart';
import 'package:test/test.dart';

import 'support/fake_pusher_server.dart';
import 'support/helpers.dart';

void main() {
  late FakePusherServer server;
  late PusherClient client;

  setUp(() async => server = await FakePusherServer.start());
  tearDown(() async {
    await client.disconnect();
    await server.close();
  });

  group('connection', () {
    test('connects and receives a socket id', () async {
      client = TarsierWebsocketClient(options: optionsFor(server));
      expect(client.connected, isFalse);
      expect(client.socketId, isNull);

      final data = await (() async {
        final event = nextClientEvent(client, 'pusher:connection_established');
        client.connect();
        return event;
      })();

      expect(data['socket_id'], '1.1000');
      expect(client.socketId, '1.1000');
      expect(client.connected, isTrue);
      expect(client.connectionState, const Connected());

      final uri = server.connections.single.uri;
      expect(uri.path, '/app/app-key');
      expect(uri.queryParameters['protocol'], '7');
    });

    test('connects automatically when autoConnect is true', () async {
      final options = optionsFor(server);
      client = PusherClient(
        options: PusherOptions(
          key: options.key,
          host: options.host,
          encrypted: false,
        ),
      );
      await server.onConnection.first.timeout(testTimeout);
    });

    test('reports state changes with the previous state', () async {
      client = PusherClient(options: optionsFor(server));
      final changes = <ConnectionStateChange>[];
      final events = <String>[];
      client
        ..onConnectionStateChange(changes.add)
        ..onConnecting(() => events.add('connecting'))
        ..onConnected(() => events.add('connected'))
        ..onDisconnecting(() => events.add('disconnecting'))
        ..onDisconnected((state) => events.add('disconnected'));

      await connectClient(client);
      await client.disconnect(1000, 'bye');

      expect(
        changes.map((c) => '${c.previousState}->${c.currentState}'),
        [
          'DISCONNECTED->CONNECTING',
          'CONNECTING->CONNECTED',
          'CONNECTED->DISCONNECTING',
          'DISCONNECTING->DISCONNECTED',
        ],
      );
      expect(
          events, ['connecting', 'connected', 'disconnecting', 'disconnected']);
      expect(client.connected, isFalse);
      expect(client.socketId, isNull);
    });

    test('can disconnect and connect again', () async {
      client = PusherClient(options: optionsFor(server));
      await connectClient(client);
      await client.disconnect();
      await client.disconnect(); // no-op

      await connectClient(client);
      expect(client.socketId, '2.2000');
      expect(server.connectionCount, 2);
    });

    test('connect() twice keeps a single connection', () async {
      client = PusherClient(options: optionsFor(server));
      client.connect();
      await connectClient(client);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(server.connectionCount, 1);
    });

    test('sendEvent returns false when not connected', () {
      client = PusherClient(options: optionsFor(server));
      expect(client.sendEvent('client-test', {}), isFalse);
    });

    test('answers server pings with a pong', () async {
      client = PusherClient(options: optionsFor(server));
      await connectClient(client);
      final pong = server.next('pusher:pong');
      server.connections.single.send('pusher:ping', {});
      await pong;
    });

    test('pings after the server activity timeout', () async {
      server.activityTimeout = 0.2;
      client = PusherClient(options: optionsFor(server));
      await connectClient(client);

      final stopwatch = Stopwatch()..start();
      await server.next('pusher:ping');
      expect(stopwatch.elapsedMilliseconds, lessThan(2000));
      // The pong keeps the connection alive.
      await server.next('pusher:ping');
      expect(server.connectionCount, 1);
    });

    test('reconnects when no pong is received', () async {
      server
        ..activityTimeout = 0.1
        ..answerPings = false;
      client = PusherClient(options: optionsFor(server, pongTimeout: 100));
      final error = nextClientEvent(client, 'pusher:error');
      final reconnected = nextClientEvent(client, 'reconnected');
      await connectClient(client);

      expect((await error)['message'], contains('no pong'));
      await reconnected;
      await eventually(() => server.connectionCount == 2);
    });

    test('reconnects and resubscribes after the connection is lost', () async {
      client = PusherClient(options: optionsFor(server));
      final channel = client.subscribe<Channel>('news');
      final firstSubscription = nextChannelEvent(
        channel,
        'pusher:subscription_succeeded',
      );
      await connectClient(client);
      await firstSubscription;
      expect(channel.subscribed, isTrue);

      final disconnected = nextClientEvent(client, 'disconnected');
      final resubscribed = server.messages
          .firstWhere(
            (m) =>
                m.event == 'pusher:subscribe' &&
                m.connection.socketId != '1.1000',
          )
          .timeout(testTimeout);

      await server.connections.single.close(4100, 'over capacity');
      final state = await disconnected as Disconnected;
      expect(state.code, 4100);
      expect(channel.subscribed, isFalse);

      expect((await resubscribed).data, {'channel': 'news'});
      await nextChannelEvent(channel, 'pusher:subscription_succeeded');
      expect(channel.subscribed, isTrue);
      expect(client.socketId, '2.2000');
    });

    test('does not reconnect after a 4000-4099 close code', () async {
      client = PusherClient(options: optionsFor(server));
      await connectClient(client);

      await server.connections.single.close(4001, 'App does not exist');
      await Future<void>.delayed(const Duration(milliseconds: 300));

      expect(server.connectionCount, 1);
      expect(client.connected, isFalse);
      expect(client.connectionState, isA<Disconnected>());
    });

    test('stops after the maximum number of reconnection attempts', () async {
      server.acceptConnections = false;
      client = PusherClient(
        options: optionsFor(server, maxReconnectionAttempts: 2),
      );
      final connectionErrors = <dynamic>[];
      client.onConnectionError(connectionErrors.add);
      final error = nextClientEvent(client, 'pusher:error');

      client.connect();

      expect((await error)['message'], 'Max reconnection attempts reached');
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(client.connectionState, isA<Disconnected>());
      expect(client.reconnectionAttempts, 3);
      expect(connectionErrors, isNotEmpty);
    });

    test('reports invalid messages as errors and keeps going', () async {
      client = PusherClient(options: optionsFor(server));
      await connectClient(client);

      final error = nextClientEvent(client, 'pusher:error');
      server.connections.single.sendRaw('not json');
      expect((await error)['message'], contains('cannot decode'));

      final missing = nextClientEvent(client, 'pusher:error');
      server.connections.single.sendRaw('{"data": 1}');
      expect((await missing)['message'], contains('missing event name'));

      expect(client.connected, isTrue);
    });

    test('forwards server errors', () async {
      client = PusherClient(options: optionsFor(server));
      await connectClient(client);
      final error = nextClientEvent(client, 'pusher:error');
      server.connections.single.send(
        'pusher:error',
        {'code': 4201, 'message': 'Pong reply not received'},
      );
      expect(await error, {'code': 4201, 'message': 'Pong reply not received'});
    });

    test('reconnect() reconnects and resubscribes', () async {
      client = PusherClient(options: optionsFor(server));
      final channel = client.subscribe<Channel>('news');
      await connectClient(client);
      await nextChannelEvent(channel, 'pusher:subscription_succeeded');

      final resubscribed = nextChannelEvent(
        channel,
        'pusher:subscription_succeeded',
      );
      client.reconnect();
      await resubscribed;
      await eventually(() => server.connectionCount == 2);
    });
  });

  group('public channels', () {
    test('subscribes once connected and receives events', () async {
      client = PusherClient(options: optionsFor(server));
      final channel = client.subscribe<Channel>('news');
      expect(channel.isPublic, isTrue);
      expect(channel.subscribed, isFalse);

      final subscribed = nextChannelEvent(
        channel,
        'pusher:subscription_succeeded',
      );
      final subscribeMessage = server.next('pusher:subscribe');
      await connectClient(client);
      expect((await subscribeMessage).data, {'channel': 'news'});
      await subscribed;
      expect(channel.subscribed, isTrue);

      final received = <String>[];
      channel
        ..bind('update',
            (Map<String, dynamic> data) => received.add('typed:${data['a']}'))
        ..bind('update',
            (dynamic data, String name) => received.add('channel:$name'))
        ..bind('*',
            (Map<String, dynamic> e) => received.add('wildcard:${e['event']}'));
      client
        ..bind('update',
            (dynamic data, String name) => received.add('global:$name'))
        ..bind('update', () => received.add('global-no-args'));

      final event = nextChannelEvent(channel, 'update');
      server.connections.single.send('update', {'a': 1}, channel: 'news');
      expect(await event, {'a': 1});

      expect(received, [
        'global:news',
        'global-no-args',
        'typed:1',
        'channel:news',
        'wildcard:update',
      ]);
    });

    test('keeps plain string payloads', () async {
      client = PusherClient(options: optionsFor(server));
      final channel = client.subscribe<Channel>('news');
      await connectClient(client);
      final event = nextChannelEvent(channel, 'text');
      server.connections.single.send('text', 'hello world', channel: 'news');
      expect(await event, 'hello world');
    });

    test('tracks the subscription count', () async {
      client = PusherClient(options: optionsFor(server));
      final channel = client.subscribe<Channel>('news');
      await connectClient(client);
      final count = nextChannelEvent(channel, 'pusher:subscription_count');
      server.connections.single.send(
        'pusher_internal:subscription_count',
        {'subscription_count': 5},
        channel: 'news',
      );
      await count;
      expect(channel.subscriptionCount, 5);
    });

    test('unbind removes listeners without breaking the subscription',
        () async {
      client = PusherClient(options: optionsFor(server));
      final channel = client.subscribe<Channel>('news');
      channel.unbind('pusher:subscription_succeeded');
      await connectClient(client);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(channel.subscribed, isTrue);

      var calls = 0;
      void listener() => calls++;
      channel
        ..bind('update', listener)
        ..unbind('update', listener);
      final other = nextChannelEvent(channel, 'update');
      server.connections.single.send('update', {}, channel: 'news');
      await other;
      expect(calls, 0);
    });

    test('unsubscribe notifies the server and removes the channel', () async {
      client = PusherClient(options: optionsFor(server));
      final channel = client.subscribe<Channel>('news');
      await connectClient(client);
      await nextChannelEvent(channel, 'pusher:subscription_succeeded');

      final message = server.next('pusher:unsubscribe');
      client.unsubscribe('news');
      expect((await message).data, {'channel': 'news'});
      expect(channel.subscribed, isFalse);
      expect(client.getChannel('news'), isNull);
      expect(client.channels, isEmpty);

      client.unsubscribe('unknown'); // no-op
    });

    test('unsubscribeAll removes every channel', () async {
      client = PusherClient(options: optionsFor(server));
      client
        ..subscribe<Channel>('a')
        ..subscribe<Channel>('b');
      await connectClient(client);
      client.unsubscribeAll();
      expect(client.channels, isEmpty);
    });

    test('channel() validates the requested type', () {
      client = PusherClient(options: optionsFor(server));
      expect(client.private('room'), isA<PrivateChannel>());
      expect(client.private('room').name, 'private-room');
      expect(client.presence('room').name, 'presence-room');
      expect(client.privateEncrypted('room'), isA<PrivateEncryptedChannel>());
      expect(
        client.privateEncrypted('room').name,
        'private-encrypted-room',
      );
      expect(
          () => client.channel<PresenceChannel>('news'), throwsArgumentError);
      expect(() => client.channel(''), throwsArgumentError);
    });
  });

  group('private channels', () {
    test('authorizes through the HTTP endpoint', () async {
      late Map<String, String> fields;
      late String? authorization;
      late String? appKey;
      server.authHandler = (f, headers) async {
        fields = f;
        authorization = headers.value('authorization');
        appKey = headers.value('x-app-key');
        return (200, jsonEncode({'auth': 'app-key:signature'}));
      };

      client = PusherClient(
        options: optionsFor(
          server,
          auth: PusherAuthOptions(
            server.authEndpoint,
            headers: {'Authorization': 'Bearer token'},
          ),
          identifier: {'device': 7},
        ),
      );
      final channel = client.private('orders');
      unawaited(channel.subscribe());
      final message = server.next('pusher:subscribe');
      final subscribed = nextChannelEvent(
        channel,
        'pusher:subscription_succeeded',
      );
      await connectClient(client);

      expect((await message).data, {
        'channel': 'private-orders',
        'auth': 'app-key:signature',
      });
      await subscribed;
      expect(channel.subscribed, isTrue);
      expect(fields, {
        'socket_id': '1.1000',
        'channel_name': 'private-orders',
        'device': '7',
      });
      expect(authorization, 'Bearer token');
      expect(appKey, 'app-key');
    });

    test('reports authorization failures', () async {
      server.authHandler = (_, __) async => (403, '{"message":"Forbidden"}');
      client = PusherClient(
        options: optionsFor(
          server,
          auth: PusherAuthOptions(server.authEndpoint),
        ),
      );
      final channel = client.private('orders', subscribe: true);
      final error = nextChannelEvent(channel, 'pusher:subscription_error');
      final legacyError = nextChannelEvent(channel, 'pusher:error');
      await connectClient(client);

      final data = await error;
      expect(data['type'], 'AuthError');
      expect(data['status'], 403);
      expect(await legacyError, contains('Unable to authenticate'));
      expect(channel.subscribed, isFalse);
    });

    test('reports invalid auth responses', () async {
      server.authHandler = (_, __) async => (200, '{"nope":1}');
      client = PusherClient(
        options: optionsFor(
          server,
          auth: PusherAuthOptions(server.authEndpoint),
        ),
      );
      final channel = client.private('orders', subscribe: true);
      final error = nextChannelEvent(channel, 'pusher:subscription_error');
      await connectClient(client);
      expect((await error)['error'], contains('auth key is missing'));
    });

    test('reports a missing auth endpoint', () async {
      client = PusherClient(options: optionsFor(server));
      final channel = client.private('orders', subscribe: true);
      final error = nextChannelEvent(channel, 'pusher:subscription_error');
      await connectClient(client);
      expect((await error)['error'], contains('No auth endpoint'));
    });

    test('uses a custom authorizer and triggers client events', () async {
      final calls = <String>[];
      client = PusherClient(
        options: optionsFor(
          server,
          auth: PusherAuthOptions(
            '',
            authorizer: (channel, socketId) {
              calls.add('$channel/$socketId');
              return {'auth': 'app-key:custom'};
            },
          ),
        ),
      );
      final channel = client.private('chat');
      expect(channel.trigger('typing'), isFalse, reason: 'not subscribed');

      unawaited(channel.subscribe());
      final subscribed = nextChannelEvent(
        channel,
        'pusher:subscription_succeeded',
      );
      await connectClient(client);
      await subscribed;
      expect(calls, ['private-chat/1.1000']);
      expect(server.authRequests, 0);

      final message = server.next('client-typing');
      expect(channel.trigger('typing', {'user': 1}), isTrue);
      final received = await message;
      expect(received.channel, 'private-chat');
      expect(received.data, {'user': 1});
    });

    test('ignores an authorization that completes after unsubscribe', () async {
      final gate = Completer<void>();
      client = PusherClient(
        options: optionsFor(
          server,
          auth: PusherAuthOptions(
            '',
            authorizer: (_, __) async {
              await gate.future;
              return {'auth': 'app-key:late'};
            },
          ),
        ),
      );
      final channel = client.private('slow', subscribe: true);
      final sent = <String>[];
      final subscription = server.messages.listen((m) => sent.add(m.event));
      await connectClient(client);

      channel.unsubscribe();
      gate.complete();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await subscription.cancel();
      expect(sent, isNot(contains('pusher:subscribe')));
    });
  });

  group('presence channels', () {
    test('tracks members', () async {
      const channelData = '{"user_id":1,"user_info":{"name":"Ann"}}';
      server.presenceData = (_) => {
            'presence': {
              'ids': ['1', '2'],
              'hash': {
                '1': {'name': 'Ann'},
                '2': {'name': 'Bob'},
              },
              'count': 2,
            },
          };
      client = PusherClient(
        options: optionsFor(
          server,
          auth: PusherAuthOptions(
            '',
            authorizer: (_, __) =>
                {'auth': 'app-key:sig', 'channel_data': channelData},
          ),
        ),
      );
      final channel = client.presence('room', subscribe: true);
      final message = server.next('pusher:subscribe');
      final subscribed = nextChannelEvent(
        channel,
        'pusher:subscription_succeeded',
      );
      await connectClient(client);

      // The channel data is sent back exactly as signed by the server.
      expect((await message).data['channel_data'], channelData);
      await subscribed;

      expect(channel.memberCount, 2);
      expect(channel.member, const Member(id: '1'));
      expect(channel.member!.info, {'name': 'Ann'});
      expect(channel.getMember('2')!.info, {'name': 'Bob'});

      final added = nextChannelEvent(channel, 'pusher:member_added');
      server.connections.single.send(
        'pusher_internal:member_added',
        {
          'user_id': 3,
          'user_info': {'name': 'Cy'}
        },
        channel: 'presence-room',
      );
      await added;
      expect(channel.members.map((m) => m.id), ['1', '2', '3']);

      final removed = nextChannelEvent(channel, 'pusher:member_removed');
      server.connections.single.send(
        'pusher_internal:member_removed',
        {'user_id': '2'},
        channel: 'presence-room',
      );
      await removed;
      expect(channel.members.map((m) => m.id), ['1', '3']);

      channel.unsubscribe();
      expect(channel.members, isEmpty);
    });
  });

  group('encrypted channels', () {
    final secret = Uint8List.fromList(List<int>.generate(32, (i) => 255 - i));

    PusherClient encryptedClient({bool withSecret = true}) => PusherClient(
          options: optionsFor(
            server,
            auth: PusherAuthOptions(
              '',
              authorizer: (_, __) => {
                'auth': 'app-key:sig',
                if (withSecret) 'shared_secret': base64Encode(secret),
              },
            ),
          ),
        );

    test('decrypts events', () async {
      client = encryptedClient();
      final channel = client.privateEncrypted('vault', subscribe: true);
      final subscribed = nextChannelEvent(
        channel,
        'pusher:subscription_succeeded',
      );
      await connectClient(client);
      await subscribed;
      expect(channel.sharedSecret, secret);

      final event = nextChannelEvent(channel, 'secret');
      server.connections.single.send(
        'secret',
        encryptPayload(secret, {'code': 42}),
        channel: 'private-encrypted-vault',
      );
      expect(await event, {'code': 42});

      final error = nextChannelEvent(channel, 'pusher:decryption_error');
      server.connections.single.send(
        'secret',
        {'ciphertext': 'AAAA', 'nonce': 'AAAA'},
        channel: 'private-encrypted-vault',
      );
      expect((await error)['event'], 'secret');

      expect(() => channel.trigger('x'), throwsUnsupportedError);
    });

    test('fails the subscription without a shared secret', () async {
      client = encryptedClient(withSecret: false);
      final channel = client.privateEncrypted('vault', subscribe: true);
      final error = nextChannelEvent(channel, 'pusher:subscription_error');
      await connectClient(client);
      expect((await error)['error'], contains('shared_secret'));
      expect(channel.subscribed, isFalse);
    });
  });
}
