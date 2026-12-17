/// Channel and event name prefixes defined by the Pusher protocol.
abstract final class ChannelPrefixes {
  /// Prefix of presence channels.
  static const String presence = 'presence-';

  /// Prefix of private channels.
  static const String private = 'private-';

  /// Prefix of private encrypted channels.
  static const String privateEncrypted = 'private-encrypted-';

  /// Prefix of client events.
  static const String client = 'client-';
}
