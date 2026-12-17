/// Debug helpers.
abstract final class DebugUtils {
  /// Whether the code runs with assertions enabled (debug mode).
  static final bool isDebug = _detectDebugMode();

  static bool _detectDebugMode() {
    var debugMode = false;
    assert(() {
      debugMode = true;
      return true;
    }());
    return debugMode;
  }
}
