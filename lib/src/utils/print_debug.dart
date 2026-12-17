import 'package:tarsier_websocket_client/src/utils/debug_utils.dart';

/// Terminal color codes for styled log outputs.
/// These ANSI escape codes enable text formatting in the console.
const green = '\x1B[32m';

/// ANSI red foreground.
const red = '\x1B[31m';

/// ANSI blue foreground.
const blue = '\x1B[34m';

/// ANSI cyan foreground.
const navyBlue = '\x1B[36m';

/// ANSI yellow foreground.
const yellow = '\x1B[33m';

/// ANSI reset.
const reset = '\x1B[0m';

/// ANSI green background.
const greenBg = '\x1B[48;5;10m';

/// ANSI red background.
const redBg = '\x1B[48;5;9m';

/// ANSI blue background.
const blueBg = '\x1B[48;5;12m';

/// ANSI light blue background.
const lightBlueBg = '\x1B[48;5;117m';

/// ANSI yellow background.
const yellowBg = '\x1B[48;5;11m';

/// Centers [text] in a field of [width] characters, enclosed in brackets.
String formatInBrackets(String text, [int width = 34]) {
  final padding = (width - text.length) ~/ 2;
  final paddedText = text.padLeft(text.length + padding).padRight(width);
  return '[$paddedText]';
}

/// Prints [object] in debug mode only.
void printDebug(Object? object) {
  if (DebugUtils.isDebug) {
    // ignore: avoid_print
    print(object);
  }
}

/// Prints an error log line in debug mode.
void printError(String tag, String message, [String character = '🚨']) {
  printDebug(
      '$red[$character ERROR  ]${formatInBrackets(tag)}: $message$reset');
}

/// Prints an info log line in debug mode.
void printInfo(String tag, String message, [String character = '💡']) {
  printDebug(
      '$blue[$character INFO   ]${formatInBrackets(tag)}: $message$reset');
}

/// Prints a warning log line in debug mode.
void printWarning(String tag, String message, [String character = '⚡']) {
  printDebug(
      '$yellow[$character WARNING]${formatInBrackets(tag)}: $message$reset');
}

/// Prints a success log line in debug mode.
void printSuccess(String tag, String message, [String character = '✅']) {
  printDebug(
      '$green[$character SUCCESS]${formatInBrackets(tag)}: $message$reset');
}

/// Prints a verbose log line in debug mode.
void printVerbose(String tag, String message, [String character = '💎']) {
  printDebug(
      '$reset[$character VERBOSE]${formatInBrackets(tag)}: $message$reset');
}

/// The severity of a log line.
enum DebugType {
  /// An error.
  error,

  /// Informational.
  info,

  /// A warning.
  warning,

  /// A success.
  success,

  /// Verbose details.
  verbose,
}

/// Prints [message] with [tag] using the style of [type], in debug mode.
void printLog({
  required String tag,
  required dynamic message,
  DebugType type = DebugType.info,
}) {
  final text = '$message';
  switch (type) {
    case DebugType.verbose:
      printVerbose(tag, text);
    case DebugType.info:
      printInfo(tag, text);
    case DebugType.error:
      printError(tag, text);
    case DebugType.warning:
      printWarning(tag, text);
    case DebugType.success:
      printSuccess(tag, text);
  }
}
