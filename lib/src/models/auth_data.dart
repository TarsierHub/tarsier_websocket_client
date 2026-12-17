import 'dart:convert';

import 'channel_data.dart';

/// The authorization data returned by the auth endpoint for private,
/// presence and encrypted channels.
class AuthData {
  /// The authentication signature (`<key>:<signature>`).
  final String auth;

  /// The channel data (presence channels only).
  final ChannelData? channelData;

  /// The raw `channel_data` string exactly as returned by the auth endpoint.
  ///
  /// The server verifies the signature against this exact string, so it is
  /// sent back unchanged when subscribing.
  final String? channelDataRaw;

  /// The base64 encoded shared secret (encrypted channels only).
  final String? sharedSecret;

  /// Creates an [AuthData].
  const AuthData({
    required this.auth,
    this.channelData,
    this.channelDataRaw,
    this.sharedSecret,
  });

  /// Creates a new instance from a json map.
  factory AuthData.fromJson(Map<dynamic, dynamic> json) {
    final rawChannelData = json['channel_data'];
    final channelDataString = switch (rawChannelData) {
      null => null,
      final String value => value,
      _ => jsonEncode(rawChannelData),
    };
    return AuthData(
      auth: (json['auth'] ?? '').toString(),
      channelData: channelDataString != null
          ? ChannelData.fromJsonString(channelDataString)
          : null,
      channelDataRaw: channelDataString,
      sharedSecret: json['shared_secret']?.toString(),
    );
  }
}
