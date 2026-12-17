import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// A minimal Pusher-protocol server for tests.
///
/// It accepts WebSocket connections on `/app/<key>`, sends
/// `pusher:connection_established`, answers subscriptions and pings, and
/// serves a configurable auth endpoint on `/auth`.
class FakePusherServer {
  FakePusherServer._(this._server);

  final HttpServer _server;
  final _connections = <FakeConnection>[];
  final _connectionsController = StreamController<FakeConnection>.broadcast();
  final _messagesController = StreamController<FakeMessage>.broadcast();

  /// Activity timeout (seconds) advertised to clients.
  num activityTimeout = 120;

  /// Whether to answer `pusher:ping` with `pusher:pong`.
  bool answerPings = true;

  /// Whether to confirm subscriptions automatically.
  bool autoConfirmSubscriptions = true;

  /// Whether to accept WebSocket upgrades (otherwise responds 503).
  bool acceptConnections = true;

  /// Presence data sent with `subscription_succeeded` of presence channels.
  Map<String, dynamic> Function(String channel)? presenceData;

  /// Handler for `POST /auth`. Receives the form fields and headers.
  Future<(int, String)> Function(
    Map<String, String> fields,
    HttpHeaders headers,
  )? authHandler;

  /// Number of auth requests received.
  int authRequests = 0;

  static Future<FakePusherServer> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final fake = FakePusherServer._(server);
    server.listen(fake._handleRequest);
    return fake;
  }

  int get port => _server.port;

  String get host => '127.0.0.1:$port';

  String get authEndpoint => 'http://127.0.0.1:$port/auth';

  /// Connections currently open.
  List<FakeConnection> get connections =>
      _connections.where((c) => !c.closed).toList();

  /// Total number of connections ever accepted.
  int connectionCount = 0;

  Stream<FakeConnection> get onConnection => _connectionsController.stream;

  Stream<FakeMessage> get messages => _messagesController.stream;

  /// Waits for the next message with the given [event] name.
  Future<FakeMessage> next(String event) =>
      messages.firstWhere((m) => m.event == event).timeout(
            const Duration(seconds: 5),
            onTimeout: () => throw TimeoutException('No "$event" received'),
          );

  Future<void> _handleRequest(HttpRequest request) async {
    if (request.uri.path == '/auth') {
      authRequests++;
      final body = await utf8.decoder.bind(request).join();
      final fields = Uri.splitQueryString(body);
      final handler = authHandler;
      final (status, response) = handler == null
          ? (404, 'no auth handler')
          : await handler(fields, request.headers);
      request.response
        ..statusCode = status
        ..headers.contentType = ContentType.json
        ..write(response);
      await request.response.close();
      return;
    }

    if (!acceptConnections || !WebSocketTransformer.isUpgradeRequest(request)) {
      request.response.statusCode = HttpStatus.serviceUnavailable;
      await request.response.close();
      return;
    }

    final socket = await WebSocketTransformer.upgrade(request);
    connectionCount++;
    final connection = FakeConnection._(
      this,
      socket,
      '$connectionCount.${connectionCount * 1000}',
      request.uri,
    );
    _connections.add(connection);
    connection.send('pusher:connection_established', {
      'socket_id': connection.socketId,
      'activity_timeout': activityTimeout,
    });
    _connectionsController.add(connection);
  }

  void _onMessage(FakeConnection connection, Map<String, dynamic> message) {
    final event = message['event'] as String;
    final data = message['data'];
    final channel = message['channel'] as String?;
    // Late messages may arrive while the server is shutting down.
    if (_messagesController.isClosed) return;
    _messagesController.add(FakeMessage(connection, event, data, channel));

    switch (event) {
      case 'pusher:ping':
        if (answerPings) connection.send('pusher:pong', {});
      case 'pusher:subscribe':
        if (autoConfirmSubscriptions) {
          final name = (data as Map)['channel'] as String;
          connection.send(
            'pusher_internal:subscription_succeeded',
            name.startsWith('presence-') && presenceData != null
                ? presenceData!(name)
                : {},
            channel: name,
          );
        }
    }
  }

  Future<void> close() async {
    for (final connection in connections) {
      await connection.close();
    }
    await _server.close(force: true);
    await _connectionsController.close();
    await _messagesController.close();
  }
}

/// A client connection accepted by [FakePusherServer].
class FakeConnection {
  FakeConnection._(this._server, this._socket, this.socketId, this.uri) {
    _socket.listen(
      (message) => _server._onMessage(
        this,
        jsonDecode(message as String) as Map<String, dynamic>,
      ),
      onDone: () => closed = true,
    );
  }

  final FakePusherServer _server;
  final WebSocket _socket;
  final String socketId;
  final Uri uri;
  bool closed = false;

  /// Sends an event. [data] is JSON encoded as a string, like Pusher does.
  void send(String event, Object? data, {String? channel}) {
    sendRaw(jsonEncode({
      'event': event,
      'data': data is String ? data : jsonEncode(data),
      if (channel != null) 'channel': channel,
    }));
  }

  void sendRaw(String message) {
    if (closed || _socket.closeCode != null) return;
    try {
      _socket.add(message);
    } on StateError {
      // The client closed the connection meanwhile.
    }
  }

  Future<void> close([int? code, String? reason]) async {
    closed = true;
    await _socket.close(code, reason);
  }
}

/// A message received by [FakePusherServer].
class FakeMessage {
  FakeMessage(this.connection, this.event, this.data, this.channel);

  final FakeConnection connection;
  final String event;
  final dynamic data;
  final String? channel;

  @override
  String toString() => 'FakeMessage($event, $data, $channel)';
}
