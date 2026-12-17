import '../channels/channel.dart';
import '../misc/channel_prefixes.dart';
import '../models/collection.dart';
import '../pusher_client_socket.dart';

/// Represents a collection of channels.
///
/// This class manages the lifecycle of channels, including creation,
/// retrieval, and clearing.
class ChannelsCollection extends Collection<Channel> {
  /// The Pusher client associated with the channels.
  final PusherClient client;

  /// Creates an instance of [ChannelsCollection].
  ChannelsCollection(this.client);

  /// Creates the right [Channel] subclass for [channelName].
  Channel _create(String channelName) {
    if (channelName.startsWith(ChannelPrefixes.privateEncrypted)) {
      return PrivateEncryptedChannel(client: client, name: channelName);
    } else if (channelName.startsWith(ChannelPrefixes.private)) {
      return PrivateChannel(client: client, name: channelName);
    } else if (channelName.startsWith(ChannelPrefixes.presence)) {
      return PresenceChannel(client: client, name: channelName);
    }
    return Channel(client: client, name: channelName);
  }

  /// Retrieves a channel by its name, creating it if it does not already
  /// exist.
  ///
  /// The [subscribe] parameter, if `true`, subscribes to the channel.
  ///
  /// Supported channel types:
  /// - **Private Encrypted Channels**: Names starting with `private-encrypted-`.
  /// - **Private Channels**: Names starting with `private-`.
  /// - **Presence Channels**: Names starting with `presence-`.
  /// - **Public Channels**: All other channel names.
  ///
  /// Throws an [ArgumentError] if the channel is not of type [T].
  T channel<T extends Channel>(String channelName, {bool subscribe = false}) {
    if (channelName.isEmpty) {
      throw ArgumentError.value(
          channelName, 'channelName', 'must not be empty');
    }

    if (!contains(channelName)) add(channelName, _create(channelName));

    final channel = get(channelName)!;
    if (channel is! T) {
      throw ArgumentError(
        'Channel "$channelName" is a ${channel.runtimeType}, not a $T',
      );
    }

    if (subscribe) channel.subscribe();

    return channel;
  }

  /// Unsubscribes from all channels and clears the collection.
  @override
  void clear() {
    forEach((channel) => channel.unsubscribe());
    super.clear();
  }
}
