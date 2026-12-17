@TestOn('vm')
library;

import 'dart:async';
import 'dart:io' as io;

import 'package:tarsier_websocket_client/tarsier_websocket_client.dart';
import 'package:test/test.dart';

import 'support/helpers.dart';

/// A plain echo WebSocket server.
class EchoServer {
  EchoServer._(this.server);

  final io.HttpServer server;
  final sockets = <io.WebSocket>[];
  final closeCodes = <int?>[];
  final closeReasons = <String?>[];
  int connections = 0;
  bool accept = true;

  static Future<EchoServer> start() async {
    final server = await io.HttpServer.bind(io.InternetAddress.loopbackIPv4, 0);
    final echo = EchoServer._(server);
    server.listen((request) async {
      if (!echo.accept) {
        request.response.statusCode = 503;
        await request.response.close();
        return;
      }
      final socket = await io.WebSocketTransformer.upgrade(request);
      echo.connections++;
      echo.sockets.add(socket);
      socket.listen(socket.add, onDone: () {
        echo.closeCodes.add(socket.closeCode);
        echo.closeReasons.add(socket.closeReason);
      });
    });
    return echo;
  }

  Uri get uri => Uri.parse('ws://127.0.0.1:${server.port}');

  Future<void> close() => server.close(force: true);
}

Future<void> waitForState<T extends SocketConnectionState>(WebSocket socket) =>
    socket.connection.firstWhere((s) => s is T).timeout(
          const Duration(seconds: 5),
        );

void main() {
  late EchoServer server;

  setUp(() async => server = await EchoServer.start());
  tearDown(() => server.close());

  test('connects, sends and receives messages', () async {
    final socket = WebSocket(server.uri);
    await waitForState<Connected>(socket);
    expect(socket.isConnected, isTrue);

    final message = socket.messages.first;
    expect(socket.send('hello'), isTrue);
    expect(await message, 'hello');

    await socket.close(1000, 'bye');
    expect(socket.connection.state, isA<Disconnected>());
    expect(socket.isClosed, isTrue);
    expect(socket.send('late'), isFalse);
  });

  test('emits the connection states in order', () async {
    final socket = WebSocket(server.uri);
    final states = <SocketConnectionState>[];
    final subscription = socket.connection.listen(states.add);
    await waitForState<Connected>(socket);
    await socket.close();
    await Future<void>.delayed(Duration.zero);
    await subscription.cancel();
    expect(states, [
      const Connecting(),
      const Connected(),
      const Disconnecting(),
      const Disconnected(),
    ]);
  });

  test('reconnects when the server closes the connection', () async {
    final socket = WebSocket(
      server.uri,
      backoff: const ConstantBackoff(Duration(milliseconds: 20)),
    );
    await waitForState<Connected>(socket);

    await eventually(() => server.sockets.length == 1);
    final reconnected = waitForState<Reconnected>(socket);
    await server.sockets.single.close(4100, 'over capacity');
    await reconnected;
    await eventually(() => server.connections == 2);

    final message = socket.messages.first;
    socket.send('again');
    expect(await message, 'again');
    await socket.close();
  });

  test('retries until the server accepts connections', () async {
    server.accept = false;
    final socket = WebSocket(
      server.uri,
      backoff: const ConstantBackoff(Duration(milliseconds: 20)),
    );
    final states = <SocketConnectionState>[];
    final subscription = socket.connection.listen(states.add);

    await socket.connection
        .where((s) => s is Reconnecting)
        .take(2)
        .last
        .timeout(const Duration(seconds: 5));
    server.accept = true;
    await waitForState<Reconnected>(socket);

    expect(
      states.whereType<Disconnected>().first.error,
      isNotNull,
      reason: 'a failed attempt carries its error',
    );
    await subscription.cancel();
    await socket.close();
  });

  test('reconnect() drops the connection and connects again', () async {
    final socket = WebSocket(
      server.uri,
      backoff: const ConstantBackoff(Duration(milliseconds: 10)),
    );
    await waitForState<Connected>(socket);
    final reconnected = waitForState<Reconnected>(socket);
    socket.reconnect();
    await reconnected;
    await eventually(() => server.connections == 2);
    await socket.close();
  });

  test('close() ignores invalid codes and truncates long reasons', () async {
    final socket = WebSocket(server.uri);
    await waitForState<Connected>(socket);
    await socket.close(1006, 'not allowed');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(server.closeCodes.single, 1005, reason: 'no status sent');

    final second = WebSocket(server.uri);
    await waitForState<Connected>(second);
    await second.close(4000, 'é' * 100);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(server.closeCodes.last, 4000);
    expect(server.closeReasons.last!.length, 61); // 122 bytes of UTF-8.
  });

  test('close() while connecting stops the connection attempt', () async {
    server.accept = false;
    final socket = WebSocket(
      server.uri,
      backoff: const ConstantBackoff(Duration(milliseconds: 10)),
    );
    await socket.close();
    server.accept = true;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(server.connections, 0);
    expect(socket.connection.state, isA<Disconnected>());
  });
}
