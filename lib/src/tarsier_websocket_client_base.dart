import 'package:tarsier_websocket_client/src/pusher_client_socket.dart';

/// A client for interacting with Pusher-protocol WebSocket servers.
///
/// [TarsierWebsocketClient] is the primary entry point of the package. It
/// behaves exactly like [PusherClient].
///
/// Example:
/// ```dart
/// final client = TarsierWebsocketClient(
///   options: PusherOptions(
///     key: 'your-app-key',
///     host: 'wss://example.com',
///     auth: PusherAuthOptions(
///       'https://example.com/broadcasting/auth',
///       headers: {'Authorization': 'Bearer token'},
///     ),
///   ),
/// );
/// ```
class TarsierWebsocketClient extends PusherClient {
  /// Creates an instance of [TarsierWebsocketClient].
  ///
  /// The [options] parameter is required and configures the connection,
  /// including server host and authentication settings.
  TarsierWebsocketClient({required super.options});
}
