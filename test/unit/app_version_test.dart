import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yomashi/widgets/home_content_layout.dart';

void main() {
  test('la versión que muestra la app es la de pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(
      r'^version:\s*([^+\s]+)',
      multiLine: true,
    ).firstMatch(pubspec)!.group(1);
    expect(HomeContentLayout.appVersion, version);
  });
}
