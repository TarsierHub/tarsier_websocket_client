// ignore_for_file: avoid_print

import 'package:tarsier_websocket_client/tarsier_websocket_client.dart';

/// Connects to a Pusher-protocol server (Pusher, Laravel Reverb,
/// Laravel WebSockets, Soketi, ...), subscribes to a few channels and
/// prints the events it receives.
Future<void> main() async {
  final client = TarsierWebsocketClient(
    options: PusherOptions(
      key: 'your-app-key',
      // Pusher Channels: use `cluster`. Self-hosted servers: use `host`.
      cluster: 'mt1',
      // host: 'ws://127.0.0.1:8080',
      auth: PusherAuthOptions(
        'https://example.com/broadcasting/auth',
        headers: {
          'Accept': 'application/json',
          'Authorization': 'Bearer your-token',
        },
      ),
      autoConnect: false,
      enableLogging: true,
    ),
  );

  // Connection events.
  client
    ..onConnectionStateChange((change) {
      print('State: ${change.previousState} -> ${change.currentState}');
    })
    ..onConnectionEstablished((data) {
      print('Connected with socket id ${client.socketId}');
    })
    ..onConnectionError((error) => print('Connection error: $error'))
    ..onError((error) => print('Error: $error'));

  // Channels can be subscribed before connecting: the subscriptions are sent
  // once the connection is established (and again after reconnections).
  final channel = client.subscribe<Channel>('my-channel');
  channel
    ..onSubscriptionSuccess(() => print('Subscribed to ${channel.name}'))
    ..bind('my-event', (data) => print('my-event: $data'));

  // Private channel, authorized through the auth endpoint.
  final privateChannel = client.private('orders', subscribe: true);
  privateChannel
    ..onSubscriptionError((error) => print('Auth failed: $error'))
    ..bind('order-shipped', (data) => print('Order shipped: $data'));

  // Presence channel, tracking who is online.
  final presence = client.presence('chat-room', subscribe: true);
  presence
    ..onSubscriptionSuccess(() {
      print('Online: ${presence.members.map((m) => m.id).join(', ')}');
    })
    ..onMemberAdded((member) => print('Joined: $member'))
    ..onMemberRemoved((member) => print('Left: $member'));

  // Listen to every event received by the client.
  client.bind('*', (Map<String, dynamic> event) {
    print('[${event['channel'] ?? '-'}] ${event['event']}');
  });

  client.connect();

  // ... later, send a client event (client events must be enabled).
  await Future<void>.delayed(const Duration(seconds: 5));
  if (privateChannel.subscribed) {
    privateChannel.trigger('typing', {'user': 'me'});
  }

  // Disconnect when done.
  await client.disconnect();
}
