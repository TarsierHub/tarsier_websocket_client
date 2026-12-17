import 'dart:convert';
import 'dart:typed_data';

import '../misc/exceptions.dart';
import '../models/auth_data.dart';
import '../utils/print_debug.dart';
import 'channel.dart';

/// Represents a private encrypted channel (`private-encrypted-`).
///
/// Events received on this channel are end-to-end encrypted with the shared
/// secret returned by the auth endpoint and are decrypted before being passed
/// to listeners. Events that fail to decrypt are reported through
/// [onDecryptionError].
class PrivateEncryptedChannel extends PrivateChannel {
  /// Creates an instance of [PrivateEncryptedChannel] with the specified
  /// [client] and [name].
  PrivateEncryptedChannel({
    required super.client,
    required super.name,
  });

  /// The shared secret for the encrypted channel.
  ///
  /// Returns the shared secret as a [Uint8List] if it exists in the
  /// authentication data; otherwise, returns `null`.
  Uint8List? get sharedSecret => authData?.sharedSecret != null
      ? base64Decode(authData!.sharedSecret!)
      : null;

  @override
  void validateAuthData(AuthData data) {
    if (data.sharedSecret == null || data.sharedSecret!.isEmpty) {
      throw PusherAuthException(
        'No shared_secret in the auth response for encrypted channel $name',
      );
    }
  }

  /// Binds a listener called when an event cannot be decrypted.
  ///
  /// The listener receives a map with the `event` name and the `error`.
  void onDecryptionError(Function listener) =>
      bind('pusher:decryption_error', listener);

  /// Handles the incoming event, decrypting the data of every non-protocol
  /// event before passing it to the listeners.
  @override
  void handleEvent(String event, [dynamic data]) {
    if (!event.startsWith('pusher:') && !event.startsWith('pusher_internal:')) {
      try {
        final secret = sharedSecret;
        if (secret == null) {
          throw StateError('SharedSecret is missing in the auth data');
        }
        if (data is! Map) {
          throw FormatException(
            'Expected encrypted payload map, got ${data.runtimeType}',
          );
        }
        data = options.decryptChannelData(
          secret,
          Map<String, dynamic>.from(data),
        );
      } catch (e) {
        options.log(
          'DECRYPTION_ERROR',
          channel: name,
          message: 'Failed to decrypt event [$event] data: $e',
          type: DebugType.error,
        );
        super.handleEvent('pusher:decryption_error', {
          'event': event,
          'error': e.toString(),
        });
        return;
      }
    }

    super.handleEvent(event, data);
  }

  /// Client events are not supported on encrypted channels.
  ///
  /// Always throws an [UnsupportedError].
  @override
  bool trigger(String event, [dynamic data]) {
    throw UnsupportedError('Cannot trigger events on an encrypted channel');
  }
}
