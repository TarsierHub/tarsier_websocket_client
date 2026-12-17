import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:pinenacl/x25519.dart' show SecretBox;
import 'package:tarsier_websocket_client/tarsier_websocket_client.dart';

import 'fake_pusher_server.dart';

const testTimeout = Duration(seconds: 5);

/// Polls [condition] until it is true, failing after [timeout].
Future<void> eventually(
  bool Function() condition, {
  Duration timeout = testTimeout,
}) async {
  final stopwatch = Stopwatch()..start();
  while (!condition()) {
    if (stopwatch.elapsed > timeout) {
      throw TimeoutException('Condition not met', timeout);
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

/// Options pointing at [server], with fast reconnections.
PusherOptions optionsFor(
  FakePusherServer server, {
  PusherAuthOptions auth = const PusherAuthOptions(''),
  int maxReconnectionAttempts = 6,
  int activityTimeout = 120000,
  int pongTimeout = 30000,
  Map<String, dynamic>? identifier,
}) =>
    PusherOptions(
      key: 'app-key',
      host: server.host,
      encrypted: false,
      autoConnect: false,
      auth: auth,
      identifier: identifier,
      maxReconnectionAttempts: maxReconnectionAttempts,
      reconnectGap: const Duration(milliseconds: 50),
      activityTimeout: activityTimeout,
      pongTimeout: pongTimeout,
    );

/// Completes with the data of the next [event] emitted by [client].
Future<dynamic> nextClientEvent(PusherClient client, String event) {
  final completer = Completer<dynamic>();
  void listener(dynamic data) {
    client.unbind(event, listener);
    if (!completer.isCompleted) completer.complete(data);
  }

  client.bind(event, listener);
  return completer.future.timeout(testTimeout);
}

/// Completes with the data of the next [event] emitted on [channel].
Future<dynamic> nextChannelEvent(Channel channel, String event) {
  final completer = Completer<dynamic>();
  void listener(dynamic data) {
    channel.unbind(event, listener);
    if (!completer.isCompleted) completer.complete(data);
  }

  channel.bind(event, listener);
  return completer.future.timeout(testTimeout);
}

/// Connects [client] and waits for the connection to be established.
Future<void> connectClient(PusherClient client) async {
  final established = nextClientEvent(client, 'pusher:connection_established');
  client.connect();
  await established;
}

/// Encrypts [data] like Pusher does for `private-encrypted-` channels.
Map<String, String> encryptPayload(Uint8List secret, Object data) {
  final encrypted = SecretBox(secret).encrypt(
    Uint8List.fromList(utf8.encode(jsonEncode(data))),
  );
  return {
    'ciphertext': base64Encode(encrypted.cipherText.toList()),
    'nonce': base64Encode(encrypted.nonce.toList()),
  };
}
