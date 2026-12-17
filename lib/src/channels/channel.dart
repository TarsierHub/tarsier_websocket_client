import 'package:meta/meta.dart';
import 'package:tarsier_websocket_client/src/collections/events_listeners.collection.dart';
import 'package:tarsier_websocket_client/src/misc/channel_prefixes.dart';
import 'package:tarsier_websocket_client/src/misc/options.dart';
import 'package:tarsier_websocket_client/src/pusher_client_socket.dart';
import 'package:tarsier_websocket_client/src/utils/print_debug.dart';

export 'presence_channel.dart';
export 'private_channel.dart';
export 'private_encrypted_channel.dart';

/// A representation of a Pusher channel.
///
/// A channel is a fundamental concept in Pusher, allowing clients to subscribe
/// to events and interact with them through events like subscription success,
/// binding to custom events, and handling received events.
///
/// Channel listeners may take no argument, the event data, or the event data
/// and the channel name: `() {}`, `(data) {}` or `(data, channel) {}`.
class Channel {
  /// The Pusher client instance associated with this channel.
  final PusherClient client;

  /// The name of the channel.
  ///
  /// Channel names can determine the type of channel:
  /// - Public: no prefix
  /// - Private: starts with `private-`
  /// - Presence: starts with `presence-`
  /// - Encrypted: starts with `private-encrypted-`
  final String name;

  /// Creates an instance of [Channel].
  ///
  /// The [client] parameter specifies the Pusher client, and [name] specifies
  /// the name of the channel.
  Channel({required this.client, required this.name});

  /// Retrieves the Pusher client options.
  PusherOptions get options => client.options;

  /// Retrieves the authentication options for the Pusher client.
  PusherAuthOptions get authOptions => options.auth;

  bool _subscribed = false;

  /// Whether the server has confirmed the subscription to this channel.
  bool get subscribed => _subscribed;

  /// Sets the value of the subscribed property.
  ///
  /// This is a protected setter intended for internal use.
  @protected
  set subscribed(bool value) {
    _subscribed = value;
  }

  int _subscriptionCount = 0;

  /// The number of connections subscribed to the channel, as reported by
  /// the server's `pusher:subscription_count` event (when enabled).
  int get subscriptionCount => _subscriptionCount;

  /// Checks if the channel is a private channel (including encrypted ones).
  ///
  /// Returns `true` if the channel name starts with `private-`.
  bool get isPrivate => name.startsWith(ChannelPrefixes.private);

  /// Checks if the channel is a presence channel.
  ///
  /// Returns `true` if the channel name starts with `presence-`.
  bool get isPresence => name.startsWith(ChannelPrefixes.presence);

  /// Checks if the channel is an encrypted channel.
  ///
  /// Returns `true` if the channel name starts with `private-encrypted-`.
  bool get isEncrypted => name.startsWith(ChannelPrefixes.privateEncrypted);

  /// Checks if the channel is a public channel.
  ///
  /// Returns `true` if the channel is neither private, presence, nor encrypted.
  bool get isPublic => !isPrivate && !isPresence && !isEncrypted;

  /// Subscribes to the channel.
  ///
  /// If the client is not connected yet, the channel is subscribed
  /// automatically once the connection is established. If the channel is
  /// already subscribed and [force] is `false`, this method does nothing.
  Future<void> subscribe([bool force = false]) async {
    if (!client.connected || client.socketId == null) return;
    if (subscribed && !force) return;

    subscribed = false;

    options.log('SUBSCRIBE', channel: name);

    client.sendEvent('pusher:subscribe', {'channel': name});
  }

  final _eventsListenersCollection = EventsListenersCollection();

  /// Binds a listener to a specified event.
  ///
  /// The [event] parameter specifies the event name (use `*` to receive
  /// every event of the channel), and [listener] is the callback function to
  /// execute when the event is triggered.
  void bind(String event, Function listener) {
    options.log(
      'EVENT_BINDING',
      event: event,
      channel: name,
      type: DebugType.verbose,
    );

    _eventsListenersCollection.bind(event, listener);
  }

  /// Unbinds listeners from a specific event.
  ///
  /// If [listener] is provided, only that listener is removed; otherwise all
  /// listeners of [event] are removed.
  void unbind(String event, [Function? listener]) {
    if (listener == null) {
      _eventsListenersCollection.unbindAll(event);
    } else {
      _eventsListenersCollection.unbind(event, listener);
    }
  }

  /// Removes every listener bound to this channel.
  void unbindAll() => _eventsListenersCollection.clear();

  /// Handles an incoming event from the Pusher server.
  ///
  /// The [event] parameter specifies the name of the event, and [data]
  /// contains the event payload.
  void handleEvent(String event, dynamic data) {
    options.log('EVENT', channel: name, event: event, data: data);

    handleInternalEvent(event, data);

    _eventsListenersCollection.handleEvent(event, data, name);
  }

  /// Updates the channel state for protocol events, before user listeners
  /// are called.
  ///
  /// Subclasses overriding this method must call `super`.
  @protected
  @mustCallSuper
  void handleInternalEvent(String event, dynamic data) {
    switch (event) {
      case 'pusher:subscription_succeeded':
        options.log(
          'SUBSCRIPTION_SUCCESS',
          channel: name,
          type: DebugType.success,
        );
        subscribed = true;
      case 'pusher:subscription_error':
        subscribed = false;
      case 'pusher:subscription_count':
        final count = data is Map ? data['subscription_count'] : null;
        if (count is int) {
          _subscriptionCount = count;
        } else if (count != null) {
          _subscriptionCount = int.tryParse('$count') ?? _subscriptionCount;
        }
    }
  }

  /// Marks the channel as not subscribed, e.g. after the connection was
  /// lost. The channel is subscribed again on the next connection.
  @internal
  @mustCallSuper
  void resetSubscription() {
    subscribed = false;
  }

  /// Unsubscribes from the channel.
  ///
  /// This removes the channel from the client's channels collection and stops
  /// receiving events for this channel.
  void unsubscribe() {
    options.log('UNSUBSCRIBE', channel: name);

    if (client.connected) {
      client.sendEvent('pusher:unsubscribe', {'channel': name});
    }

    resetSubscription();

    client.channelsCollection.remove(name);
  }

  /// Binds a listener to the subscription success event.
  ///
  /// This event is triggered when the server confirms the subscription.
  /// For presence channels, the listener receives the presence data.
  void onSubscriptionSuccess(Function listener) {
    bind('pusher:subscription_succeeded', listener);
  }

  /// Binds a listener to the subscription error event.
  ///
  /// This event is triggered when the subscription fails, e.g. because the
  /// channel could not be authorized. The listener receives a map with
  /// `type`, `error` and, for HTTP failures, `status`.
  void onSubscriptionError(Function listener) {
    bind('pusher:subscription_error', listener);
  }

  /// Binds a listener to the subscription count event.
  ///
  /// The listener receives a map containing `subscription_count`. The server
  /// must have subscription counting enabled.
  void onSubscriptionCount(Function listener) =>
      bind('pusher:subscription_count', listener);

  /// Binds a listener to the subscription success event.
  @Deprecated('Use onSubscriptionSuccess instead.')
  void onInternalSubscriptionSuccess(Function listener) {
    onSubscriptionSuccess(listener);
  }

  @override
  String toString() => '$runtimeType(name: $name, subscribed: $subscribed)';
}
