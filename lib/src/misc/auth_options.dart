import 'dart:async';

/// A custom channel authorizer.
///
/// Receives the [channelName] and the connection's [socketId] and must
/// return the auth response, i.e. a map containing `auth` and, depending on
/// the channel type, `channel_data` (presence) or `shared_secret`
/// (encrypted).
typedef PusherAuthorizer = FutureOr<Map<String, dynamic>> Function(
  String channelName,
  String socketId,
);

/// Represents the options for authentication with the Pusher service.
///
/// [PusherAuthOptions] defines the endpoint and headers used during the
/// authentication process. These options are used to authenticate private,
/// presence and encrypted channels.
class PusherAuthOptions {
  /// The endpoint URL for the authentication requests.
  ///
  /// This is the server endpoint that handles the authentication for private
  /// or presence channels (e.g. `https://example.com/broadcasting/auth`).
  final String endpoint;

  /// The headers sent with the authentication requests.
  ///
  /// Defaults to `{'Accept': 'application/json'}`. You can include additional
  /// headers such as authorization tokens.
  final Map<String, String> headers;

  /// An optional custom authorizer.
  ///
  /// When provided, it is used instead of sending an HTTP request to
  /// [endpoint]. Useful for custom auth flows (GraphQL, signed requests, ...).
  final PusherAuthorizer? authorizer;

  /// Creates an instance of [PusherAuthOptions].
  ///
  /// The [endpoint] specifies the authentication endpoint. The optional
  /// [headers] parameter allows customization of the headers sent with
  /// authentication requests.
  const PusherAuthOptions(
    this.endpoint, {
    this.headers = const {
      'Accept': 'application/json',
    },
    this.authorizer,
  });

  /// Returns a string representation of the [PusherAuthOptions] instance.
  ///
  /// Header values are redacted because they usually contain credentials.
  @override
  String toString() {
    final redacted = headers.map((key, _) => MapEntry(key, '***'));
    return 'AuthOptions(endpoint: $endpoint, headers: $redacted)';
  }
}
