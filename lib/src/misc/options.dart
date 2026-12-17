import 'dart:convert';
import 'dart:typed_data';

import 'package:pinenacl/api.dart' show ByteList;
import 'package:pinenacl/x25519.dart' show SecretBox;
import 'package:tarsier_websocket_client/src/utils/print_debug.dart';
import 'package:tarsier_websocket_client/src/version.dart';

import 'auth_options.dart';

export 'auth_options.dart';

/// Signature of a custom decryption handler for encrypted channels.
typedef ChannelDecryptionHandler = Map<String, dynamic> Function(
  Uint8List sharedSecret,
  Map<String, dynamic> data,
);

/// Configuration options for the Pusher client.
///
/// [PusherOptions] provides customizable settings for connecting to the
/// Pusher server, including connection parameters, authentication, logging,
/// and reconnection behavior.
class PusherOptions {
  /// The application's unique key used for authentication.
  final String key;

  /// The WebSocket host.
  ///
  /// May be a bare host (`example.com`), a host with port
  /// (`example.com:6001`) or a full URL (`wss://example.com/ws`). A path is
  /// kept as a prefix of `/app/<key>`, which is useful behind reverse proxies.
  ///
  /// If not provided, the Pusher host for [cluster] is used.
  final String? host;

  /// The port used for non-encrypted WebSocket connections (default: 80).
  ///
  /// Ignored when [host] already contains a port.
  final int wsPort;

  /// The port used for encrypted WebSocket connections (default: 443).
  ///
  /// Ignored when [host] already contains a port.
  final int wssPort;

  /// Whether to use encrypted WebSocket connections.
  ///
  /// Defaults to `true`, which uses `wss`. Set to `false` to use `ws`.
  /// Ignored when [host] contains a scheme.
  final bool encrypted;

  /// The cluster used to connect to Pusher.
  ///
  /// Example: `eu`, `us2`, `mt1`. Used to build the host when [host] is not
  /// provided.
  final String? cluster;

  /// Time without any message from the server (in milliseconds) after which
  /// the client pings the server to check the connection is still alive.
  ///
  /// Defaults to `120000` (2 minutes). When the server advertises a shorter
  /// `activity_timeout`, the server's value is used.
  final int activityTimeout;

  /// Time to wait for a `pusher:pong` reply (in milliseconds) before the
  /// connection is considered dead and is re-established.
  ///
  /// Defaults to `30000` (30 seconds).
  final int pongTimeout;

  /// Custom query parameters appended to the connection URI.
  ///
  /// They are merged over the protocol defaults ([defaultParameters]).
  final Map<String, String> parameters;

  /// Additional parameters sent with every channel authorization request.
  final Map<String, dynamic>? identifier;

  /// Authentication options for private, presence and encrypted channels.
  final PusherAuthOptions auth;

  /// Whether to enable logging for client actions.
  ///
  /// Defaults to `false`. Logs are only printed in debug mode.
  final bool enableLogging;

  /// Whether to automatically connect the client upon initialization.
  ///
  /// Defaults to `true`.
  final bool autoConnect;

  /// Maximum number of consecutive reconnection attempts.
  ///
  /// Defaults to `6`. After this limit, the client stops trying and
  /// disconnects. Set it to a negative value to retry forever.
  final int maxReconnectionAttempts;

  /// Delay between reconnection attempts.
  ///
  /// Defaults to 2 seconds.
  final Duration reconnectGap;

  /// Maximum time to wait for the WebSocket handshake.
  ///
  /// Defaults to 60 seconds.
  final Duration connectionTimeout;

  /// Optional handler for decrypting encrypted channel data.
  ///
  /// If not provided, [defaultChannelDecryptionHandler] is used.
  final ChannelDecryptionHandler? channelDecryption;

  /// The query parameters always sent when connecting, as required by the
  /// Pusher protocol.
  static const Map<String, String> defaultParameters = {
    'client': 'tarsier-websocket-client-dart',
    'protocol': '7',
    'version': packageVersion,
    'flash': 'false',
  };

  /// Creates an instance of [PusherOptions].
  ///
  /// Only [key] is required. [auth] is only needed for private, presence and
  /// encrypted channels.
  const PusherOptions({
    required this.key,
    this.cluster,
    this.host,
    this.wsPort = 80,
    this.wssPort = 443,
    this.encrypted = true,
    this.activityTimeout = 120000,
    this.pongTimeout = 30000,
    this.parameters = const {},
    this.identifier,
    this.auth = const PusherAuthOptions(''),
    this.enableLogging = false,
    this.autoConnect = true,
    this.maxReconnectionAttempts = 6,
    this.reconnectGap = const Duration(seconds: 2),
    this.connectionTimeout = const Duration(seconds: 60),
    this.channelDecryption,
  });

  /// The WebSocket URI built from these options.
  ///
  /// Throws a [FormatException] if [host] cannot be parsed.
  Uri get uri {
    final defaultScheme = encrypted ? 'wss' : 'ws';
    final rawHost = host?.trim();

    Uri hostUri;
    if (rawHost == null || rawHost.isEmpty) {
      hostUri = Uri(
        scheme: defaultScheme,
        host: cluster != null && cluster!.isNotEmpty
            ? 'ws-$cluster.pusher.com'
            : 'ws.pusher.com',
      );
    } else if (rawHost.contains('://')) {
      hostUri = Uri.parse(rawHost);
    } else {
      hostUri = Uri.parse('$defaultScheme://$rawHost');
    }

    final scheme = switch (hostUri.scheme) {
      'http' => 'ws',
      'https' => 'wss',
      'ws' || 'wss' => hostUri.scheme,
      _ => defaultScheme,
    };

    final port =
        hostUri.hasPort ? hostUri.port : (scheme == 'wss' ? wssPort : wsPort);

    var basePath = hostUri.path;
    while (basePath.endsWith('/')) {
      basePath = basePath.substring(0, basePath.length - 1);
    }

    return Uri(
      scheme: scheme,
      host: hostUri.host,
      port: port,
      path: '$basePath/app/$key',
      queryParameters: {
        ...defaultParameters,
        ...parameters,
        ...hostUri.queryParameters,
      },
    );
  }

  /// Logs a message when [enableLogging] is `true`.
  ///
  /// The [level] parameter is used as the log tag. The optional [channel],
  /// [event], [data] and [message] provide additional context.
  void log(
    String level, {
    String? channel,
    String? event,
    dynamic data,
    dynamic message,
    DebugType type = DebugType.info,
  }) {
    if (!enableLogging) return;

    final tag = [
      'PUSHER_',
      if (channel != null) 'CHANNEL_',
      level,
    ].join();

    final logData = <String, dynamic>{
      if (channel != null) 'channel': channel,
      if (event != null) 'event': event,
      if (data != null) 'data': data,
      if (message != null) 'message': message,
    };

    String value;
    try {
      value = jsonEncode(logData, toEncodable: (object) => object.toString());
    } catch (_) {
      value = logData.toString();
    }

    printLog(tag: tag, message: value, type: type);
  }

  /// Decrypts channel data using the provided shared secret and data.
  ///
  /// Uses the [channelDecryption] handler if provided, otherwise defaults
  /// to [defaultChannelDecryptionHandler].
  Map<String, dynamic> decryptChannelData(
    Uint8List sharedSecret,
    Map<String, dynamic> data,
  ) =>
      (channelDecryption ?? defaultChannelDecryptionHandler)(
        sharedSecret,
        data,
      );

  /// Default handler for decrypting encrypted channel data.
  ///
  /// Expects `data` to contain base64 encoded `ciphertext` and `nonce`
  /// fields, encrypted with NaCl `secretbox` using [sharedSecret], as sent
  /// by Pusher for `private-encrypted-` channels.
  ///
  /// Throws a [FormatException] if the fields are missing.
  Map<String, dynamic> defaultChannelDecryptionHandler(
    Uint8List sharedSecret,
    Map<String, dynamic> data,
  ) {
    final cipherText = data['ciphertext'];
    final nonce = data['nonce'];
    if (cipherText is! String || nonce is! String) {
      throw FormatException(
        'Unexpected format for encrypted event, expected object with '
        '`ciphertext` and `nonce` fields, got: $data',
      );
    }

    final secretBox = SecretBox(sharedSecret);
    final decrypted = secretBox.decrypt(
      ByteList(base64Decode(cipherText)),
      nonce: base64Decode(nonce),
    );

    final decoded = jsonDecode(utf8.decode(decrypted));
    if (decoded is Map<String, dynamic>) return decoded;
    throw FormatException(
      'Decrypted event data must be a JSON object, got ${decoded.runtimeType}',
    );
  }
}
