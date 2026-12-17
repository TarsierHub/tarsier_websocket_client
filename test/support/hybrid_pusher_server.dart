import 'package:stream_channel/stream_channel.dart';

import 'fake_pusher_server.dart';

/// Entry point used by `spawnHybridUri` to run a [FakePusherServer] on the
/// VM for browser tests. Sends the server port, then greets every channel
/// subscription with a `greeting` event.
Future<void> hybridMain(StreamChannel<Object?> channel) async {
  final server = await FakePusherServer.start();
  server.messages.listen((message) {
    if (message.event == 'pusher:subscribe') {
      final name = (message.data as Map)['channel'] as String;
      message.connection.send('greeting', {'hello': 'web'}, channel: name);
    }
  });
  channel.sink.add(server.port);
  // Stop the server when the test closes the channel.
  await channel.stream.drain<void>();
  await server.close();
}
