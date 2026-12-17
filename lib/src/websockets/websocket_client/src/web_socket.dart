import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import 'backoff/backoff.dart';
import 'backoff/binary_exponential_backoff.dart';
import 'connect/connect_stub.dart'
    if (dart.library.io) 'connect/connect_io.dart';
import 'connection.dart';
import 'socket_connection_state.dart';

/// The default connection timeout duration.
const _defaultTimeout = Duration(seconds: 60);

/// {@template web_socket}
/// A reusable, auto-reconnecting WebSocket client.
///
/// The connection is opened as soon as the instance is created. When the
/// connection is lost (or cannot be established), the client goes through
/// the [Disconnected] and [Reconnecting] states and tries again after the
/// delay given by its [Backoff] strategy, until [close] is called.
///
/// Works on every platform: `dart:io` platforms support custom [headers] and
/// a WebSocket-level ping interval; on the web both are ignored because
/// browsers do not allow them.
/// {@endtemplate}
class WebSocket {
  /// {@macro web_socket}
  WebSocket(
    Uri uri, {
    Iterable<String>? protocols,
    Duration? pingInterval,
    Map<String, dynamic>? headers,
    Backoff? backoff,
    Duration? timeout,
  })  : _uri = uri,
        _protocols = protocols,
        _pingInterval = pingInterval,
        _headers = headers,
        _backoff = backoff ??
            BinaryExponentialBackoff(
              initial: const Duration(milliseconds: 100),
              maximumStep: 7,
            ),
        _timeout = timeout ?? _defaultTimeout {
    unawaited(_connect());
  }

  final Uri _uri;
  final Iterable<String>? _protocols;
  final Map<String, dynamic>? _headers;
  final Duration? _pingInterval;
  final Backoff _backoff;
  final Duration _timeout;

  final _messageController = StreamController<dynamic>.broadcast();
  final _connectionController = ConnectionController();

  Timer? _backoffTimer;
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _channelSubscription;
  bool _isClosedByClient = false;

  /// The URI this socket connects to.
  Uri get uri => _uri;

  /// The stream of messages received from the WebSocket server.
  Stream<dynamic> get messages => _messageController.stream;

  /// The WebSocket [Connection], a stream of [SocketConnectionState]s.
  Connection get connection => _connectionController;

  /// Whether the socket is currently open and able to send messages.
  bool get isConnected {
    final state = _connectionController.state;
    return _channel != null && (state is Connected || state is Reconnected);
  }

  /// Whether [close] has been called.
  bool get isClosed => _isClosedByClient;

  Future<void> _connect() async {
    if (_isClosedByClient) return;

    final WebSocketChannel channel;
    try {
      channel = connectChannel(
        _uri,
        protocols: _protocols,
        headers: _headers,
        pingInterval: _pingInterval,
      );
      _channel = channel;
      await channel.ready.timeout(_timeout);
    } catch (error, stackTrace) {
      final failed = _channel;
      _channel = null;
      _closeChannelQuietly(failed);
      _onConnectionLost(error: error, stackTrace: stackTrace);
      return;
    }

    if (_isClosedByClient || !identical(_channel, channel)) {
      _closeChannelQuietly(channel);
      return;
    }

    _connectionController.add(
      _connectionController.state is Reconnecting
          ? const Reconnected()
          : const Connected(),
    );
    _backoff.reset();

    Object? lastError;
    StackTrace? lastStackTrace;
    _channelSubscription = channel.stream.listen(
      (message) {
        if (!_messageController.isClosed) _messageController.add(message);
      },
      onError: (Object error, StackTrace stackTrace) {
        lastError = error;
        lastStackTrace = stackTrace;
      },
      onDone: () {
        if (!identical(_channel, channel)) return;
        _channel = null;
        _channelSubscription = null;
        _onConnectionLost(
          code: channel.closeCode,
          reason: channel.closeReason,
          error: lastError,
          stackTrace: lastStackTrace,
        );
      },
    );
  }

  void _onConnectionLost({
    int? code,
    String? reason,
    Object? error,
    StackTrace? stackTrace,
  }) {
    if (_isClosedByClient) return;

    _connectionController.add(
      Disconnected(
        code: code,
        reason: reason,
        error: error,
        stackTrace: stackTrace,
      ),
    );

    // A listener may have closed the socket in reaction to the
    // disconnection (e.g. because a reconnection limit was reached).
    if (_isClosedByClient) return;

    _connectionController.add(const Reconnecting());
    if (_isClosedByClient) return;

    _backoffTimer?.cancel();
    _backoffTimer = Timer(_backoff.next(), () => unawaited(_connect()));
  }

  /// Drops the current connection and immediately starts reconnecting.
  ///
  /// Useful when the connection looks dead (e.g. a pong was never received).
  /// Does nothing once [close] has been called.
  void reconnect() {
    if (_isClosedByClient) return;
    final channel = _channel;
    if (channel == null) {
      // Not connected: skip any pending backoff and try right away.
      if (_backoffTimer?.isActive ?? false) {
        _backoffTimer!.cancel();
        unawaited(_connect());
      }
      return;
    }

    _channel = null;
    unawaited(_channelSubscription?.cancel());
    _channelSubscription = null;
    _closeChannelQuietly(channel);
    _onConnectionLost(code: channel.closeCode, reason: channel.closeReason);
  }

  /// Enqueues [message] to be transmitted to the server.
  ///
  /// Returns `false` (and drops the message) when the socket is not
  /// connected.
  bool send(dynamic message) {
    final channel = _channel;
    if (channel == null || !isConnected) return false;
    try {
      channel.sink.add(message);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Closes the connection and frees any resources.
  ///
  /// [code] must be `1000` or within `3000-4999` to be sent to the server;
  /// any other value is ignored. [reason] is truncated to the 123 bytes
  /// allowed by the WebSocket protocol.
  ///
  /// The returned future completes once the connection is closed.
  Future<void> close([int? code, String? reason]) async {
    if (_isClosedByClient) return;
    _isClosedByClient = true;
    _backoffTimer?.cancel();

    final closeCode = _validCloseCode(code);
    final closeReason = closeCode == null ? null : _validCloseReason(reason);

    _connectionController.add(const Disconnecting());

    final channel = _channel;
    _channel = null;
    final subscription = _channelSubscription;
    _channelSubscription = null;

    if (channel != null) {
      try {
        await channel.sink
            .close(closeCode, closeReason)
            .timeout(const Duration(seconds: 5));
      } catch (_) {
        // The connection is going away anyway.
      }
    }
    await subscription?.cancel();

    _connectionController.add(Disconnected(code: code, reason: reason));
    await _messageController.close();
    await _connectionController.close();
  }

  void _closeChannelQuietly(WebSocketChannel? channel) {
    if (channel == null) return;
    // ignore: discarded_futures
    channel.sink.close().catchError((_) => null);
  }

  static int? _validCloseCode(int? code) {
    if (code == null) return null;
    if (code == 1000 || (code >= 3000 && code <= 4999)) return code;
    return null;
  }

  static String? _validCloseReason(String? reason) {
    if (reason == null) return null;
    final buffer = StringBuffer();
    var length = 0;
    for (final rune in reason.runes) {
      final char = String.fromCharCode(rune);
      length += utf8.encode(char).length;
      if (length > 123) break;
      buffer.write(char);
    }
    return buffer.toString();
  }
}
