/// Thrown (and reported through `pusher:subscription_error`) when a private,
/// presence or encrypted channel cannot be authorized.
class PusherAuthException implements Exception {
  /// A description of the failure.
  final String message;

  /// The HTTP status code returned by the auth endpoint, if any.
  final int? statusCode;

  /// The raw response body returned by the auth endpoint, if any.
  final String? body;

  /// Creates a [PusherAuthException].
  const PusherAuthException(this.message, {this.statusCode, this.body});

  @override
  String toString() => statusCode == null
      ? 'PusherAuthException: $message'
      : 'PusherAuthException($statusCode): $message';
}
