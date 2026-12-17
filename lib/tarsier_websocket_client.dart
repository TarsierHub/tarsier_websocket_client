/// Tarsier WebSocket Client Library
///
/// A Pusher-protocol WebSocket client for Dart and Flutter. Connect to
/// Pusher Channels, Laravel Reverb, Laravel WebSockets or Soketi, subscribe
/// to public, private, presence and encrypted channels, and handle
/// real-time events on every platform (including the web).
///
/// Example:
/// ```dart
/// import 'package:tarsier_websocket_client/tarsier_websocket_client.dart';
///
/// final client = TarsierWebsocketClient(
///   options: PusherOptions(
///     key: 'your-app-key',
///     cluster: 'mt1',
///     auth: PusherAuthOptions(
///       'https://example.com/broadcasting/auth',
///       headers: {'Authorization': 'Bearer token'},
///     ),
///   ),
/// );
///
/// client.subscribe('my-channel').bind('my-event', (data) => print(data));
/// ```
library;

export 'src/channels/channel.dart';
export 'src/misc/channel_prefixes.dart';
export 'src/misc/exceptions.dart';
export 'src/misc/options.dart';
export 'src/models/auth_data.dart';
export 'src/models/channel_data.dart';
export 'src/models/connection_state_change.dart';
export 'src/models/member.dart';
export 'src/pusher_client_socket.dart';
export 'src/tarsier_websocket_client_base.dart';
export 'src/utils/debug_utils.dart';
export 'src/utils/print_debug.dart';
export 'src/version.dart';
export 'src/websockets/websocket_client/web_socket_client.dart';
