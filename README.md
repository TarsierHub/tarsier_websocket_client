<p align="center">
  <a href="https://pub.dev/packages/tarsier_websocket_client">
    <img height="160" src="https://raw.githubusercontent.com/marianz-bonfire/tarsier_websocket_client/master/assets/logo160.png">
  </a>
  <h1 align="center">Tarsier WebSocket Client</h1>
</p>

<p align="center">
  <a href="https://pub.dev/packages/tarsier_websocket_client">
    <img src="https://img.shields.io/pub/v/tarsier_websocket_client?label=pub.dev&labelColor=333940&logo=dart">
  </a>
  <a href="https://pub.dev/packages/tarsier_websocket_client/score">
    <img src="https://img.shields.io/pub/points/tarsier_websocket_client?color=2E8B57&label=pub%20points">
  </a>
  <a href="https://github.com/marianz-bonfire/tarsier_websocket_client/actions/workflows/dart.yml">
    <img src="https://github.com/marianz-bonfire/tarsier_websocket_client/actions/workflows/dart.yml/badge.svg">
  </a>
  <a href="https://tarsier-marianz.blogspot.com">
    <img src="https://img.shields.io/static/v1?label=website&message=tarsier-marianz&labelColor=135d34&logo=blogger&logoColor=white&color=fd3a13">
  </a>
</p>

<p align="center">
  <a href="https://pub.dev/documentation/tarsier_websocket_client/latest/">Documentation</a> •
  <a href="https://github.com/marianz-bonfire/tarsier_websocket_client/issues">Issues</a> •
  <a href="https://github.com/marianz-bonfire/tarsier_websocket_client/tree/master/example">Example</a> •
  <a href="https://github.com/marianz-bonfire/tarsier_websocket_client/blob/master/LICENSE">License</a> •
  <a href="https://pub.dev/packages/tarsier_websocket_client">Pub.dev</a>
</p>


**Tarsier WebSocket Client** is a Dart package for managing WebSocket connections and real-time event handling. It implements the Pusher WebSocket protocol (version 7) used by [pusher.com](https://pusher.com/docs/channels/) and by self-hosted servers such as [Laravel WebSockets](https://beyondco.de/docs/laravel-websockets/getting-started/introduction), [Laravel Reverb](https://reverb.laravel.com) and [Soketi](https://soketi.app).

It is written in pure Dart and runs on **every platform**: Android, iOS, macOS, Windows, Linux and the **web** (JavaScript and WebAssembly).


## ✨ Features
- **WebSocket Connection Management**: Connect, disconnect, reconnect and observe the connection state.
- **Channel Types**:
    - `Public Channels`: Basic channels without authentication.
    - `Private Channels`: Secure channels requiring authentication, with client events.
    - `Presence Channels`: Channels tracking online members.
    - `Private Encrypted Channels`: End-to-end encrypted channels (NaCl `secretbox`).
- **Event Handling**: Bind and unbind listeners per channel, globally, or for every event (`*`).
- **Authentication**: HTTP auth endpoint (e.g. Laravel's `/broadcasting/auth`) or a custom authorizer.
- **Reliable Connections**: Automatic reconnection with configurable attempts and delay,
  activity checks (ping/pong), and automatic re-subscription of channels after reconnecting.
- **All Platforms**: No `dart:io` dependency on the web; works on Flutter and plain Dart.
- **Logging**: Configurable logging for debugging and monitoring.

<p align="center">
  <a href="https://pub.dev/packages/tarsier_websocket_client">
    <img src="https://raw.githubusercontent.com/marianz-bonfire/tarsier_websocket_client/master/example/flutter_example/assets/NvdCYXm98i.png">
  </a>
</p>

## 👋 Compatibility
This package is designed for the **Pusher WebSocket protocol**.

- ✅ Pusher (pusher.com)
- ✅ Laravel WebSockets (BeyondCode)
- ⏳ Laravel Reverb and Soketi: they implement the same protocol and are expected to work, but have
  not yet been verified by the maintainers. Feedback is welcome!


## 🚀 Installation
Add the package to your `pubspec.yaml`:
```yaml
dependencies:
  tarsier_websocket_client: ^2.0.0
```
Or run:
```sh
dart pub add tarsier_websocket_client
```
Import it in your Dart code:
```dart
import 'package:tarsier_websocket_client/tarsier_websocket_client.dart';
```

## 📒 Usage

### Basic setup

```dart
import 'package:tarsier_websocket_client/tarsier_websocket_client.dart';

void main() {
  final client = TarsierWebsocketClient(
    options: PusherOptions(
      key: 'your-app-key',
      cluster: 'mt1', // Pusher Channels
      auth: PusherAuthOptions(
        'https://example.com/broadcasting/auth',
        headers: {'Authorization': 'Bearer your-token'},
      ),
    ),
  );

  client.onConnectionStateChange((change) {
    print('${change.previousState} -> ${change.currentState}');
  });
  client.onConnectionError((error) => print('Connection error: $error'));
  client.onError((error) => print('Error: $error'));

  // Subscribe to a public channel. Subscriptions made before the connection
  // is established are sent as soon as it is.
  final channel = client.subscribe<Channel>('my-channel');
  channel.bind('my-event', (data) {
    print('Event received: $data');
  });
}
```

`autoConnect` is `true` by default. Set it to `false` and call `client.connect()` to connect later.
Call `await client.disconnect()` when you are done.

### Self-hosted servers (Laravel WebSockets, Reverb, Soketi)

```dart
final client = TarsierWebsocketClient(
  options: PusherOptions(
    key: 'your-app-key',
    host: '192.168.1.10', // also accepts 'host:port' or 'wss://host/path'
    wsPort: 6001,
    encrypted: false, // `true` (default) uses wss and wssPort (443)
    auth: PusherAuthOptions(
      'http://192.168.1.10/broadcasting/auth',
      headers: {
        'Accept': 'application/json',
        'Authorization': 'Bearer your-token',
      },
    ),
  ),
);
```

### Private channels

```dart
final orders = client.private('orders', subscribe: true); // private-orders
orders.onSubscriptionError((error) => print('Auth failed: $error'));
orders.bind('order-shipped', (data) => print(data));

// Client events (must be enabled on the server).
if (orders.subscribed) orders.trigger('typing', {'user': 1}); // client-typing
```

### Presence channels

```dart
final room = client.presence('chat', subscribe: true); // presence-chat
room.onSubscriptionSuccess(() {
  print('Online: ${room.members.map((m) => m.id)}');
  print('Me: ${room.member}');
});
room.onMemberAdded((member) => print('Joined: $member'));
room.onMemberRemoved((member) => print('Left: $member'));
```

### Encrypted channels

```dart
final vault = client.privateEncrypted('vault', subscribe: true);
vault.bind('secret-event', (data) => print(data)); // already decrypted
vault.onDecryptionError((error) => print(error));
```

### Listening to every event

```dart
client.bind('*', (event) {
  print('${event['channel']}: ${event['event']} -> ${event['data']}');
});
```

Listeners may take no argument, the event data, or the data and the channel name:

```dart
client.bind('my-event', () => print('called'));
client.bind('my-event', (data) => print(data));
client.bind('my-event', (data, channel) => print('$channel: $data'));
```

### Custom authorization

```dart
final client = TarsierWebsocketClient(
  options: PusherOptions(
    key: 'your-app-key',
    auth: PusherAuthOptions(
      '',
      authorizer: (channelName, socketId) async {
        // Call your API and return its JSON response:
        // {"auth": "...", "channel_data": "...", "shared_secret": "..."}
        return await myApi.authorize(channelName, socketId);
      },
    ),
  ),
);
```

### Logging

```dart
final client = TarsierWebsocketClient(
  options: PusherOptions(
    key: 'your-app-key',
    enableLogging: true, // logs are printed in debug mode only
  ),
);
```

## ⚒️ API Reference

### Classes
- `TarsierWebsocketClient` / `PusherClient`: Main entry point for managing the connection and channels.
- `PusherOptions`: Connection options (host, cluster, ports, timeouts, reconnection, logging, ...).
- `PusherAuthOptions`: Authentication options for private, presence and encrypted channels.
- `Channel`: Public channels.
- `PrivateChannel`: Channels requiring authentication.
- `PresenceChannel`: Channels with presence tracking (`members`, `member`, `memberCount`).
- `PrivateEncryptedChannel`: End-to-end encrypted channels.

### Client methods
- `connect()`, `disconnect([code, reason])`, `reconnect()`
- `subscribe(name)`, `private(name)`, `presence(name)`, `privateEncrypted(name)`, `channel(name)`
- `unsubscribe(name)`, `unsubscribeAll()`, `getChannel(name)`, `channels`
- `bind(event, listener)`, `unbind(event, [listener])`, `unbindAll()`, `sendEvent(event, [data, channel])`
- `onConnectionStateChange`, `onConnecting`, `onConnected`, `onConnectionEstablished`, `onReconnecting`,
  `onReconnected`, `onDisconnecting`, `onDisconnected`, `onConnectionError`, `onError`

### Channel methods
- `bind(event, listener)`, `unbind(event, [listener])`, `unbindAll()`, `unsubscribe()`
- `onSubscriptionSuccess`, `onSubscriptionError`, `onSubscriptionCount`
- `trigger(event, [data])` (private and presence channels)

## 🔄 Migrating from 1.x
- `PusherAuthOptions` takes the endpoint as its first positional argument: `PusherAuthOptions('https://...')`.
- `WebSocketChannel` and `IOWebSocketChannel` are no longer re-exported: import
  `package:web_socket_channel` directly if you need them.
- `disconnect()` and `Channel.subscribe()` return a `Future`; `sendEvent()` and `trigger()` return a `bool`.

See the [CHANGELOG](https://github.com/marianz-bonfire/tarsier_websocket_client/blob/master/CHANGELOG.md) for details.

## 🎖️ License
This project is licensed under the [MIT License](https://mit-license.org/). See the LICENSE file for details.
## 🐞 Contributing
Contributions are welcome! Please submit a pull request or file an issue for any bugs or feature requests
on [GitHub](https://github.com/marianz-bonfire/tarsier_websocket_client).
