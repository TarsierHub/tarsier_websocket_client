import 'dart:async';
import 'dart:convert';

import 'package:meta/meta.dart';
import 'package:tarsier_websocket_client/src/channels/channel.dart';
import 'package:tarsier_websocket_client/src/collections/channels.collection.dart';
import 'package:tarsier_websocket_client/src/collections/events_listeners.collection.dart';
import 'package:tarsier_websocket_client/src/misc/channel_prefixes.dart';
import 'package:tarsier_websocket_client/src/misc/options.dart';
import 'package:tarsier_websocket_client/src/models/connection_state_change.dart';
import 'package:tarsier_websocket_client/src/utils/print_debug.dart';
import 'package:tarsier_websocket_client/src/websockets/websocket_client/web_socket_client.dart';

/// A client for connecting to a Pusher-protocol server (Pusher Channels,
/// Laravel Reverb, Laravel WebSockets, Soketi, ...).
///
/// The [PusherClient] handles establishing and maintaining a WebSocket
/// connection, managing channels, and handling events from the server.
///
/// Event listeners may take no argument, the event data, or the event data
/// and the channel name: `() {}`, `(data) {}` or `(data, channel) {}`.
class PusherClient {
  /// Configuration options for the client.
  ///
  /// These options include connection settings, authentication details,
  /// and event handling configurations.
  final PusherOptions options;

  /// Creates an instance of [PusherClient].
  ///
  /// The [options] parameter is required and provides configuration details
  /// for the client. If `options.autoConnect` is `true` (the default), the
  /// client connects immediately.
  PusherClient({required this.options}) {
    if (options.autoConnect) connect();
  }

  WebSocket? _socket;
  StreamSubscription<SocketConnectionState>? _stateSubscription;
  StreamSubscription<dynamic>? _messageSubscription;

  String? _socketId;

  /// The unique socket ID assigned by the server upon connection.
  ///
  /// `null` until the `pusher:connection_established` event is received.
  String? get socketId => _socketId;

  bool _connected = false;

  /// Whether the WebSocket connection to the server is currently open.
  bool get connected => _connected;

  SocketConnectionState _connectionState = const Disconnected();

  /// The current connection state of the client.
  SocketConnectionState get connectionState => _connectionState;

  int _reconnectionAttempts = 0;

  /// The number of consecutive reconnection attempts since the last
  /// successful connection.
  int get reconnectionAttempts => _reconnectionAttempts;

  Duration? _serverActivityTimeout;
  Timer? _activityTimer;
  Timer? _pongTimer;

  final _eventsListeners = EventsListenersCollection();

  /// Internal collection of active channels.
  ///
  /// This is used to manage the lifecycle and subscriptions of channels.
  @internal
  late final channelsCollection = ChannelsCollection(this);

  /// Establishes a connection to the server.
  ///
  /// Does nothing if the client is already connected or connecting. Once
  /// connected, every channel created with this client is (re)subscribed.
  /// Lost connections are re-established automatically, up to
  /// [PusherOptions.maxReconnectionAttempts] times in a row.
  void connect() {
    if (_socket != null) return;

    final Uri uri;
    try {
      uri = options.uri;
    } catch (error) {
      options.log(
        'CONNECTION_ERROR',
        message: 'Invalid connection options: $error',
        type: DebugType.error,
      );
      _onEvent('connection_error', error);
      return;
    }

    options.log('CONNECT', data: {'uri': uri.toString()});

    _reconnectionAttempts = 0;
    _serverActivityTimeout = null;

    final socket = WebSocket(
      uri,
      backoff: ConstantBackoff(options.reconnectGap),
      timeout: options.connectionTimeout,
    );
    _socket = socket;

    _stateSubscription = socket.connection.listen((state) {
      if (identical(_socket, socket)) _onConnectionStateChange(state);
    });
    _messageSubscription = socket.messages.listen((message) {
      if (identical(_socket, socket)) _onMessageReceived(message);
    });
  }

  /// Disconnects from the server.
  ///
  /// Optionally, a [code] (`1000` or `3000-4999`) and [reason] can be sent
  /// to the server. Channels are kept and subscribed again if [connect] is
  /// called later; use [unsubscribeAll] to drop them.
  ///
  /// The returned future completes once the connection is closed.
  Future<void> disconnect([int? code, String? reason]) async {
    final socket = _socket;
    if (socket == null) return;

    options.log(
      'DISCONNECT',
      data: {'code': code, 'reason': reason},
      type: DebugType.warning,
    );

    _socket = null;
    final stateSubscription = _stateSubscription;
    final messageSubscription = _messageSubscription;
    _stateSubscription = null;
    _messageSubscription = null;

    _onConnectionStateChange(const Disconnecting());

    await stateSubscription?.cancel();
    await messageSubscription?.cancel();
    await socket.close(code, reason);

    _onConnectionStateChange(Disconnected(code: code, reason: reason));
  }

  /// Drops the current connection and connects again right away.
  ///
  /// Channels are subscribed again once the new connection is established.
  /// If the client is not connected, this behaves like [connect].
  void reconnect() {
    final socket = _socket;
    if (socket == null) {
      connect();
    } else {
      socket.reconnect();
    }
  }

  static String _stateName(SocketConnectionState state) => switch (state) {
        Connecting() => 'CONNECTING',
        Connected() => 'CONNECTED',
        Reconnecting() => 'RECONNECTING',
        Reconnected() => 'RECONNECTED',
        Disconnecting() => 'DISCONNECTING',
        Disconnected() => 'DISCONNECTED',
        _ => state.runtimeType.toString().toUpperCase(),
      };

  /// Handles changes in the WebSocket connection state.
  void _onConnectionStateChange(SocketConnectionState state) {
    final previous = _connectionState;
    if (previous == state) return;

    _connectionState = state;
    _connected = state is Connected || state is Reconnected;

    final change = ConnectionStateChange(
      previousState: _stateName(previous),
      currentState: _stateName(state),
    );

    options.log(
      'CONNECTION_STATE_CHANGED',
      message: 'The connection state changed from ${change.previousState} '
          'to ${change.currentState}',
      type: state is Disconnecting
          ? DebugType.warning
          : (state is Disconnected ? DebugType.error : DebugType.info),
    );

    _onEvent('connection_state_changed', change);

    switch (state) {
      case Connecting():
        _onEvent('connecting', null);
      case Connected():
        _onEvent('connected', null);
      case Reconnecting():
        _reconnectionAttempts++;
        _onEvent('reconnecting', null);
        final max = options.maxReconnectionAttempts;
        if (max >= 0 && _reconnectionAttempts > max) {
          const message = 'Max reconnection attempts reached';
          options.log('RECONNECT_FAILED',
              message: message, type: DebugType.error);
          _onEvent('pusher:error', {'code': null, 'message': message});
          unawaited(disconnect(null, message));
        }
      case Reconnected():
        _onEvent('reconnected', null);
      case Disconnecting():
        _stopActivityTimers();
        _onEvent('disconnecting', null);
      case Disconnected():
        _onDisconnected(state);
    }
  }

  void _onDisconnected(Disconnected state) {
    _stopActivityTimers();
    _connected = false;
    _socketId = null;
    channelsCollection.forEach((channel) => channel.resetSubscription());

    _onEvent('disconnected', state);

    // The socket is still set only when the disconnection was not requested
    // with [disconnect].
    final socket = _socket;
    if (socket == null) return;

    if (state.error != null) {
      options.log(
        'CONNECTION_ERROR',
        message: 'Error: ${state.error}',
        type: DebugType.error,
      );
      _onEvent('connection_error', state.error);
    }

    final code = state.code;
    if (code != null && code >= 4000 && code < 4100) {
      // Pusher protocol: 4000-4099 means the connection must not be retried.
      final reason = state.reason ?? 'Connection refused by the server';
      options.log(
        'CONNECTION_REFUSED',
        message: '$code: $reason',
        type: DebugType.error,
      );
      unawaited(disconnect(null, reason));
    } else if (code != null && code >= 4200 && code < 4300) {
      // Pusher protocol: 4200-4299 means reconnect immediately.
      scheduleMicrotask(() {
        if (identical(_socket, socket)) socket.reconnect();
      });
    }
  }

  /// Handles a successful `pusher:connection_established` event.
  void _onConnectionEstablished(dynamic data) {
    options.log('CONNECTION_ESTABLISHED', data: data, type: DebugType.success);

    final map = data is Map ? data : const {};
    _socketId = map['socket_id']?.toString();
    final serverTimeout = map['activity_timeout'];
    _serverActivityTimeout = serverTimeout is num
        ? Duration(milliseconds: (serverTimeout * 1000).round())
        : null;
    _connected = true;
    _reconnectionAttempts = 0;
    _resetActivityTimer();
    _reSubscribe();
  }

  Duration get _activityTimeout {
    final client = Duration(milliseconds: options.activityTimeout);
    final server = _serverActivityTimeout;
    return server != null && server > Duration.zero && server < client
        ? server
        : client;
  }

  /// Schedules a ping after [PusherOptions.activityTimeout] without any
  /// message from the server.
  void _resetActivityTimer() {
    _stopActivityTimers();
    if (!_connected) return;
    _activityTimer = Timer(_activityTimeout, _sendActivityCheck);
  }

  void _sendActivityCheck() {
    if (!_connected) return;

    options.log('PING', type: DebugType.verbose);
    sendEvent('pusher:ping', {});

    _pongTimer = Timer(Duration(milliseconds: options.pongTimeout), () {
      options.log(
        'PONG_TIMEOUT',
        message: 'No pong received, reconnecting',
        type: DebugType.warning,
      );
      _onEvent('pusher:error', {
        'code': null,
        'message': 'Activity timeout: no pong received from the server',
      });
      _socket?.reconnect();
    });
  }

  void _stopActivityTimers() {
    _activityTimer?.cancel();
    _activityTimer = null;
    _pongTimer?.cancel();
    _pongTimer = null;
  }

  /// Handles incoming WebSocket messages.
  void _onMessageReceived(dynamic message) {
    options.log('MESSAGE_RECEIVED', message: message, type: DebugType.success);

    // Any message proves that the connection is alive.
    _resetActivityTimer();

    final String text;
    if (message is String) {
      text = message;
    } else if (message is List<int>) {
      text = utf8.decode(message, allowMalformed: true);
    } else {
      _onInvalidMessage(message, 'unsupported message type');
      return;
    }

    final Object? event;
    try {
      event = jsonDecode(text);
    } on FormatException {
      _onInvalidMessage(text, 'cannot decode message JSON');
      return;
    }

    if (event is! Map || event['event'] is! String) {
      _onInvalidMessage(text, 'missing event name');
      return;
    }

    final eventName = (event['event'] as String).replaceFirst(
      'pusher_internal:',
      'pusher:',
    );
    final channel = event['channel']?.toString();

    dynamic data = event['data'];
    if (data is String) {
      try {
        data = jsonDecode(data);
      } on FormatException {
        // Plain string payload: keep it as is.
      }
    }

    if (channel == null) _handleInternalEvent(eventName, data);

    _onEvent(eventName, data, channel);
  }

  void _onInvalidMessage(Object? message, String reason) {
    options.log(
      'INVALID_MESSAGE',
      message: 'Invalid message "$message": $reason',
      type: DebugType.error,
    );
    _onEvent('pusher:error', {
      'code': null,
      'message': 'Invalid message received: $reason',
    });
  }

  /// Handles connection-level protocol events before user listeners.
  void _handleInternalEvent(String event, dynamic data) {
    switch (event) {
      case 'pusher:connection_established':
        _onConnectionEstablished(data);
      case 'pusher:ping':
        options.log('PONG', type: DebugType.verbose);
        sendEvent('pusher:pong', {});
      case 'pusher:error':
        options.log('SERVER_ERROR', data: data, type: DebugType.error);
    }
  }

  /// Dispatches an event to the global listeners and to its channel.
  void _onEvent(String event, dynamic data, [String? channel]) {
    _eventsListeners.handleEvent(event, data, channel);

    if (channel != null) {
      channelsCollection.get(channel)?.handleEvent(event, data);
    }
  }

  /// Binds a global listener to an event.
  ///
  /// The listener is called for the event on every channel, as well as for
  /// connection events. Use `*` as [event] to listen to every event; the
  /// listener then receives a map with `event`, `data` and `channel` keys.
  void bind(String event, Function listener) {
    options.log('EVENT_BINDING', event: event, type: DebugType.verbose);

    _eventsListeners.bind(event, listener);
  }

  /// Unbinds global listeners from an event.
  ///
  /// If [listener] is provided, only that listener is removed; otherwise all
  /// listeners of [event] are removed.
  void unbind(String event, [Function? listener]) {
    if (listener == null) {
      _eventsListeners.unbindAll(event);
    } else {
      _eventsListeners.unbind(event, listener);
    }
  }

  /// Removes every global listener.
  void unbindAll() => _eventsListeners.clear();

  /// Sends an event to the server.
  ///
  /// The [event] parameter specifies the event name. The optional [data]
  /// parameter is the event payload, and [channel] specifies the target
  /// channel. Returns `false` if the client is not connected.
  bool sendEvent(String event, [dynamic data, String? channel]) {
    final socket = _socket;
    if (socket == null || !socket.isConnected) {
      options.log(
        'SEND_EVENT_ERROR',
        event: event,
        channel: channel,
        message: 'Not connected',
        type: DebugType.error,
      );
      return false;
    }

    options.log('SEND_EVENT', event: event, channel: channel, data: data);
    return socket.send(jsonEncode({
      'event': event,
      'data': data,
      if (channel != null) 'channel': channel,
    }));
  }

  /// Binds a listener to the connection state change event.
  ///
  /// The [listener] is invoked with a [ConnectionStateChange] whenever the
  /// client's connection state changes.
  void onConnectionStateChange(Function(ConnectionStateChange) listener) =>
      bind('connection_state_changed', listener);

  /// Binds a listener to the connecting event.
  void onConnecting(Function listener) => bind('connecting', listener);

  /// Binds a listener to the connected event, emitted when the WebSocket
  /// connection opens.
  void onConnected(Function listener) => bind('connected', listener);

  /// Binds a listener to the `pusher:connection_established` event, emitted
  /// once the server has assigned a [socketId].
  void onConnectionEstablished(Function listener) =>
      bind('pusher:connection_established', listener);

  /// Binds a listener to the reconnecting event.
  void onReconnecting(Function listener) => bind('reconnecting', listener);

  /// Binds a listener to the reconnected event.
  void onReconnected(Function listener) => bind('reconnected', listener);

  /// Binds a listener to the disconnecting event.
  void onDisconnecting(Function listener) => bind('disconnecting', listener);

  /// Binds a listener to the disconnected event. The listener receives the
  /// [Disconnected] state, with the close code and reason if any.
  void onDisconnected(Function listener) => bind('disconnected', listener);

  /// Binds a listener to the connection error event.
  ///
  /// The [listener] is invoked with the error that caused the connection to
  /// fail or to be lost.
  void onConnectionError(Function(dynamic error) listener) =>
      bind('connection_error', listener);

  /// Binds a listener to the error event.
  ///
  /// This event is triggered for errors sent by the server (a map with
  /// `code` and `message`) and for client errors such as pong timeouts.
  void onError(Function(dynamic error) listener) =>
      bind('pusher:error', listener);

  /// All channels created with this client.
  List<Channel> get channels => channelsCollection.all();

  /// Returns the channel named [channelName] if it exists, without creating
  /// it.
  Channel? getChannel(String channelName) =>
      channelsCollection.get(channelName);

  /// Returns a channel by its name, creating it if needed.
  ///
  /// The optional [subscribe] parameter, if set to `true`, subscribes to the
  /// channel before returning it.
  T channel<T extends Channel>(String channelName, {bool subscribe = false}) =>
      channelsCollection.channel<T>(channelName, subscribe: subscribe);

  /// Returns a private channel by its name.
  ///
  /// If the name does not start with `private-`, it is automatically
  /// prefixed.
  PrivateChannel private(String channelName, {bool subscribe = false}) =>
      channel(
        channelName.startsWith(ChannelPrefixes.private)
            ? channelName
            : '${ChannelPrefixes.private}$channelName',
        subscribe: subscribe,
      );

  /// Returns a private encrypted channel by its name.
  ///
  /// If the name does not start with `private-encrypted-`, it is
  /// automatically prefixed.
  PrivateEncryptedChannel privateEncrypted(
    String channelName, {
    bool subscribe = false,
  }) =>
      channel(
        channelName.startsWith(ChannelPrefixes.privateEncrypted)
            ? channelName
            : '${ChannelPrefixes.privateEncrypted}$channelName',
        subscribe: subscribe,
      );

  /// Returns a presence channel by its name.
  ///
  /// If the name does not start with `presence-`, it is automatically
  /// prefixed.
  PresenceChannel presence(String channelName, {bool subscribe = false}) =>
      channel(
        channelName.startsWith(ChannelPrefixes.presence)
            ? channelName
            : '${ChannelPrefixes.presence}$channelName',
        subscribe: subscribe,
      );

  /// Subscribes to a channel by its name and returns it.
  ///
  /// If the client is not connected yet, the subscription is sent as soon as
  /// the connection is established.
  T subscribe<T extends Channel>(String channelName) =>
      channel<T>(channelName, subscribe: true);

  /// Unsubscribes from a channel by its name.
  ///
  /// This removes the channel from the client's channels. Does nothing if
  /// the channel does not exist.
  void unsubscribe(String channelName) =>
      channelsCollection.get(channelName)?.unsubscribe();

  /// Unsubscribes from all channels.
  void unsubscribeAll() => channelsCollection.clear();

  /// Re-subscribes to all channels, after a (re)connection.
  void _reSubscribe() => channelsCollection.forEach(
        (channel) => channel.subscribe(true),
      );
}
