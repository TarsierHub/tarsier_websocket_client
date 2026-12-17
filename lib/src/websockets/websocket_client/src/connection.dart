import 'dart:async';

import 'socket_connection_state.dart';

/// An object which contains information regarding the
/// current WebSocket connection.
///
/// Listening to a [Connection] immediately emits the current [state],
/// followed by every subsequent state change.
abstract class Connection extends Stream<SocketConnectionState> {
  /// The current state of the WebSocket connection.
  SocketConnectionState get state;
}

/// {@template connection_controller}
/// A WebSocket connection controller.
/// {@endtemplate}
class ConnectionController extends Connection {
  /// {@macro connection_controller}
  ConnectionController()
      : _state = const Connecting(),
        _controller = StreamController<SocketConnectionState>.broadcast();

  SocketConnectionState _state;
  final StreamController<SocketConnectionState> _controller;

  @override
  SocketConnectionState get state => _state;

  @override
  bool get isBroadcast => true;

  @override
  StreamSubscription<SocketConnectionState> listen(
    void Function(SocketConnectionState event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    // `Stream.multi` runs its callback synchronously on listen, so no state
    // change can slip in between emitting the current state and subscribing
    // to future ones.
    final stream = Stream<SocketConnectionState>.multi((controller) {
      controller.add(_state);
      if (_controller.isClosed) {
        controller.close();
        return;
      }
      final subscription = _controller.stream.listen(
        controller.add,
        onError: controller.addError,
        onDone: controller.close,
      );
      controller
        ..onPause = subscription.pause
        ..onResume = subscription.resume
        ..onCancel = subscription.cancel;
    });

    return stream.distinct().listen(
          onData,
          onError: onError,
          onDone: onDone,
          cancelOnError: cancelOnError,
        );
  }

  /// Notifies listeners of a new connection [state].
  void add(SocketConnectionState state) {
    if (_controller.isClosed) return;
    _state = state;
    _controller.add(state);
  }

  /// Closes the controller's stream.
  Future<void> close() => _controller.close();
}
