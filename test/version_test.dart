@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:tarsier_websocket_client/tarsier_websocket_client.dart';
import 'package:test/test.dart';

void main() {
  test('packageVersion matches pubspec.yaml and the CHANGELOG', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version =
        RegExp(r'^version:\s*(\S+)', multiLine: true).firstMatch(pubspec)!;
    expect(packageVersion, version.group(1));
    expect(
      LineSplitter.split(File('CHANGELOG.md').readAsStringSync()).first,
      '## $packageVersion',
    );
  });
}
