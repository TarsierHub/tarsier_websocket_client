import 'package:web_socket_channel/web_socket_channel.dart';

/// Opens a [WebSocketChannel] to [uri].
///
/// This implementation is used on platforms without `dart:io` (the web).
/// Browsers do not allow custom headers or ping intervals on WebSockets, so
/// [headers] and [pingInterval] are ignored here.
WebSocketChannel connectChannel(
  Uri uri, {
  Iterable<String>? protocols,
  Map<String, dynamic>? headers,
  Duration? pingInterval,
}) =>
    WebSocketChannel.connect(uri, protocols: protocols);
