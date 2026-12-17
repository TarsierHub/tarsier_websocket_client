import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';

import '../misc/channel_prefixes.dart';
import '../misc/exceptions.dart';
import '../models/auth_data.dart';
import '../models/member.dart';
import '../utils/print_debug.dart';
import 'channel.dart';

/// Represents a private channel, which requires the user to be authorized.
///
/// Subscribing first authorizes the connection against
/// [PusherAuthOptions.endpoint] (or [PusherAuthOptions.authorizer]) and then
/// sends the signed subscription to the server. Private channels also allow
/// sending client events with [trigger].
class PrivateChannel extends Channel {
  /// Creates a [PrivateChannel] instance with the specified [client] and
  /// [name].
  PrivateChannel({
    required super.client,
    required super.name,
  });

  /// The id of the authenticated user, available for presence channels once
  /// the channel has been authorized.
  String? userId;

  /// The user member of the channel.
  ///
  /// Returns a [Member] instance if [userId] is not null; otherwise `null`.
  Member? get member => userId != null
      ? Member(id: userId!, info: authData?.channelData?.userInfo)
      : null;

  /// The data returned by the last successful authorization.
  AuthData? authData;

  int _subscribeAttempt = 0;

  /// Subscribes to the private channel.
  ///
  /// Authorizes the connection, then sends the subscription request. If the
  /// client is not connected or the channel is already subscribed (unless
  /// [force] is `true`), nothing happens; the channel is subscribed
  /// automatically once the client connects.
  ///
  /// Authorization failures are reported through the
  /// `pusher:subscription_error` event (see [onSubscriptionError]) and the
  /// channel's `pusher:error` event.
  @override
  Future<void> subscribe([bool force = false]) async {
    if (!client.connected || client.socketId == null) return;
    if (subscribed && !force) return;

    subscribed = false;
    final attempt = ++_subscribeAttempt;
    final socketId = client.socketId!;

    options.log('SUBSCRIBE', channel: name);

    try {
      final response = await authorize(socketId);

      // Ignore outdated responses: the channel was unsubscribed, subscribed
      // again, or the connection changed while waiting.
      if (!_isCurrentAttempt(attempt, socketId)) return;

      final data = AuthData.fromJson(response);
      validateAuthData(data);
      authData = data;
      userId = data.channelData?.userId;

      client.sendEvent('pusher:subscribe', {
        'channel': name,
        'auth': data.auth,
        if (data.channelDataRaw != null) 'channel_data': data.channelDataRaw,
      });
    } catch (error) {
      if (!_isCurrentAttempt(attempt, socketId)) return;

      options.log(
        'AUTH_ERROR',
        channel: name,
        message: error.toString(),
        type: DebugType.error,
      );
      handleEvent('pusher:subscription_error', {
        'type': 'AuthError',
        'error': error.toString(),
        if (error is PusherAuthException && error.statusCode != null)
          'status': error.statusCode,
      });
      handleEvent(
        'pusher:error',
        'Unable to authenticate channel $name: $error',
      );
    }
  }

  bool _isCurrentAttempt(int attempt, String socketId) =>
      attempt == _subscribeAttempt &&
      client.connected &&
      client.socketId == socketId &&
      identical(client.channelsCollection.get(name), this);

  /// Requests the authorization data for this channel.
  ///
  /// Uses [PusherAuthOptions.authorizer] when provided, otherwise posts
  /// `socket_id`, `channel_name` and [PusherOptions.identifier] to
  /// [PusherAuthOptions.endpoint].
  ///
  /// Throws a [PusherAuthException] when the response is invalid.
  @protected
  Future<Map<String, dynamic>> authorize(String socketId) async {
    final authorizer = authOptions.authorizer;
    if (authorizer != null) {
      final result = await authorizer(name, socketId);
      if (!result.containsKey('auth')) {
        throw PusherAuthException(
          'Invalid authorizer result [$result], auth key is missing',
        );
      }
      return result;
    }

    if (authOptions.endpoint.isEmpty) {
      throw const PusherAuthException(
        'No auth endpoint configured, set PusherOptions.auth',
      );
    }

    final body = <String, String>{
      'socket_id': socketId,
      'channel_name': name,
      ...?options.identifier?.map(
        (key, value) => MapEntry(key, value?.toString() ?? ''),
      ),
    };

    final response = await http.post(
      Uri.parse(authOptions.endpoint),
      body: body,
      headers: {
        ...authOptions.headers,
        'x-app-key': options.key,
      },
    );

    options.log(
      'AUTH_RESPONSE',
      channel: name,
      data: {
        'options': '$authOptions',
        'status': response.statusCode,
        'response': response.body,
      },
    );

    if (response.statusCode != 200) {
      throw PusherAuthException(
        'Unable to authenticate channel $name',
        statusCode: response.statusCode,
        body: response.body,
      );
    }

    final Object? data;
    try {
      data = jsonDecode(response.body);
    } on FormatException {
      throw PusherAuthException(
        'Invalid auth response, expected JSON',
        statusCode: response.statusCode,
        body: response.body,
      );
    }

    if (data is! Map) {
      throw PusherAuthException(
        'Invalid auth response data [$data], expected Map got ${data.runtimeType}',
        statusCode: response.statusCode,
        body: response.body,
      );
    }
    if (!data.containsKey('auth')) {
      throw PusherAuthException(
        'Invalid auth response data [$data], auth key is missing',
        statusCode: response.statusCode,
        body: response.body,
      );
    }
    return Map<String, dynamic>.from(data);
  }

  /// Validates the authorization data before subscribing.
  ///
  /// Throw to abort the subscription.
  @protected
  void validateAuthData(AuthData data) {}

  @override
  void resetSubscription() {
    super.resetSubscription();
    // Invalidate any authorization still in flight.
    _subscribeAttempt++;
  }

  /// Sends a client event to the channel.
  ///
  /// If the event name does not start with `client-`, it is prefixed with it.
  /// The channel must be subscribed and client events must be enabled on the
  /// server. Returns `true` if the event was sent.
  bool trigger(String event, [dynamic data]) {
    if (!subscribed) {
      final errorMessage =
          'Unable to trigger event [$event] because channel [$name] is not yet subscribed';
      options.log(
        'TRIGGER_ERROR',
        channel: name,
        message: errorMessage,
        type: DebugType.error,
      );

      handleEvent('pusher:error', errorMessage);
      return false;
    }

    if (!event.startsWith(ChannelPrefixes.client)) {
      event = '${ChannelPrefixes.client}$event';
    }

    options.log('TRIGGER', channel: name, event: event, data: data);

    return client.sendEvent(event, data, name);
  }
}
