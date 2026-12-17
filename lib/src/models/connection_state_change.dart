/// Describes a transition of the client's connection state.
///
/// States are reported as upper-case names: `CONNECTING`, `CONNECTED`,
/// `RECONNECTING`, `RECONNECTED`, `DISCONNECTING` and `DISCONNECTED`.
class ConnectionStateChange {
  /// The current connection state. The state the connection has transitioned
  /// to.
  final String? currentState;

  /// The previous connections state. The state the connection has transitioned
  /// from.
  final String? previousState;

  /// Creates a [ConnectionStateChange].
  const ConnectionStateChange({
    this.currentState,
    this.previousState,
  });

  @override
  String toString() =>
      'ConnectionStateChange(previousState: $previousState, currentState: $currentState)';
}
