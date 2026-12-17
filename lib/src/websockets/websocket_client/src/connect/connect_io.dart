import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Opens a [WebSocketChannel] to [uri] using `dart:io`.
///
/// Supports custom [headers] and a WebSocket-level [pingInterval].
WebSocketChannel connectChannel(
  Uri uri, {
  Iterable<String>? protocols,
  Map<String, dynamic>? headers,
  Duration? pingInterval,
}) =>
    IOWebSocketChannel.connect(
      uri,
      protocols: protocols,
      headers: headers,
      pingInterval: pingInterval,
    );
