import 'dart:async';

import '../models/collection.dart';

/// Manages a collection of event listeners.
///
/// This class allows binding, unbinding, and handling event listeners.
/// It also supports wildcard (`*`) listeners for handling all events.
///
/// Listeners may accept no argument, the event data, or the event data and
/// the channel name: `() {}`, `(data) {}` and `(data, channel) {}` are all
/// valid. Wildcard listeners receive a single map with `event`, `data` and
/// (when applicable) `channel` keys.
class EventsListenersCollection extends Collection<List<Function>> {
  /// Binds a listener to a specific event.
  ///
  /// If the listener is already bound to the event, it will not be added
  /// again.
  void bind(String event, Function listener) {
    add(event, []);
    final listeners = get(event)!;
    if (!listeners.contains(listener)) listeners.add(listener);
  }

  /// Unbinds a specific listener from an event.
  void unbind(String event, Function listener) {
    final listeners = get(event);
    if (listeners == null) return;
    listeners.remove(listener);
    if (listeners.isEmpty) remove(event);
  }

  /// Unbinds all listeners from a specific event.
  void unbindAll(String event) => remove(event);

  /// Whether at least one listener is bound to [event].
  bool hasListeners(String event) => get(event)?.isNotEmpty ?? false;

  /// Handles an incoming event and invokes the associated listeners.
  ///
  /// The optional [channel] parameter specifies the channel where the event
  /// occurred. An exception thrown by a listener does not prevent the other
  /// listeners from being called; it is reported to the current [Zone].
  void handleEvent(String event, dynamic data, [String? channel]) {
    final listeners = get(event);
    if (listeners != null) {
      // Iterate over a copy: listeners may (un)bind while being called.
      for (final listener in List<Function>.of(listeners)) {
        _guard(() => _invoke(listener, data, channel));
      }
    }

    final wildcards = get('*');
    if (wildcards != null) {
      final payload = {
        'event': event,
        'data': data,
        if (channel != null) 'channel': channel,
      };
      for (final listener in List<Function>.of(wildcards)) {
        _guard(() => _invoke(listener, payload, null));
      }
    }
  }

  static void _invoke(Function listener, dynamic data, String? channel) {
    if (channel != null && listener is Function(Never, Never)) {
      Function.apply(listener, [data, channel]);
    } else if (listener is Function(Never)) {
      Function.apply(listener, [data]);
    } else if (listener is Function()) {
      listener();
    } else if (listener is Function(Never, Null)) {
      // Two-argument listener with a nullable channel, for a channel-less
      // event.
      Function.apply(listener, [data, null]);
    } else if (listener is Function(Never, Never)) {
      // Requires a (non-null) channel name: not applicable to channel-less
      // events such as connection events.
      return;
    } else {
      Function.apply(listener, [data]);
    }
  }

  static void _guard(void Function() body) {
    try {
      body();
    } catch (error, stackTrace) {
      Zone.current.handleUncaughtError(error, stackTrace);
    }
  }
}
