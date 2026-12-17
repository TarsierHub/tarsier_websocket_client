@TestOn('browser')
library;

import 'dart:async';

import 'package:tarsier_websocket_client/tarsier_websocket_client.dart';
import 'package:test/test.dart';

void main() {
  test('connects, subscribes and receives events in the browser', () async {
    final server = spawnHybridUri('support/hybrid_pusher_server.dart');
    // Numbers may arrive as doubles when compiled to WebAssembly.
    final port = (await server.stream.first as num).toInt();

    final client = TarsierWebsocketClient(
      options: PusherOptions(
        key: 'app-key',
        host: '127.0.0.1:$port',
        encrypted: false,
      ),
    );
    addTearDown(() async {
      await client.disconnect();
      server.sink.add('done');
      await server.sink.close();
    });

    final channel = client.subscribe<Channel>('news');
    final subscribed = Completer<void>();
    final greeting = Completer<dynamic>();
    channel
      ..onSubscriptionSuccess(subscribed.complete)
      ..bind('greeting', greeting.complete);

    await subscribed.future.timeout(const Duration(seconds: 10));
    expect(client.connected, isTrue);
    expect(client.socketId, isNotNull);
    expect(channel.subscribed, isTrue);
    expect(
      await greeting.future.timeout(const Duration(seconds: 10)),
      {'hello': 'web'},
    );
  });
}
