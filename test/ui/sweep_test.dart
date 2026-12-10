import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every Dart file under [dir], with its text.
Map<String, String> _sources(String dir) => {
  for (final f in Directory(dir).listSync(recursive: true))
    if (f is File && f.path.endsWith('.dart'))
      f.path.replaceAll(r'\', '/'): f.readAsStringSync(),
};

/// The files of [sources] whose text matches [pattern].
List<String> _hits(Map<String, String> sources, Pattern pattern) => [
  for (final MapEntry(key: path, value: text) in sources.entries)
    if (text.contains(pattern)) path,
]..sort();

void main() {
  final lib = _sources('lib');

  group('nothing round, no shadow, no gradient in lib/', () {
    for (final token in [
      'BorderRadius',
      'Radius.circular',
      'BoxShadow',
      'Gradient(',
      'BoxShape.circle',
      'CircleBorder',
      'StadiumBorder',
      'OvalBorder',
      'RoundedRectangleBorder',
      'drawCircle',
      'drawOval',
      'drawRRect',
    ]) {
      test(token, () => expect(_hits(lib, token), isEmpty));
    }
  });

  test('no Material switch: switches are square PixelSwitches', () {
    expect(_hits(lib, RegExp(r'(?<![A-Za-z_])Switch(\.adaptive)?\(')), isEmpty);
    expect(_hits(lib, 'SwitchListTile'), isEmpty);
  });

  test('colours are tokens: no Color(0x outside theme.dart', () {
    expect(
      _hits(lib, 'Color(0x').where((p) => p != 'lib/ui/theme.dart'),
      isEmpty,
    );
  });

  test('every fontFamily is a MeskType constant', () {
    final bad = <String>[];
    final family = RegExp(r'fontFamily:\s*([\w.]+)');
    for (final MapEntry(key: path, value: text) in lib.entries) {
      for (final m in family.allMatches(text)) {
        final name = m.group(1)!;
        final ok = path == 'lib/ui/theme.dart'
            ? const {'pixel', 'mono', 'MeskType.pixel', 'MeskType.mono'}
            : const {'MeskType.pixel', 'MeskType.mono'};
        if (!ok.contains(name)) bad.add('$path: $name');
      }
    }
    expect(bad, isEmpty);
  });

  test('the old fonts are gone', () {
    for (final name in ['CormorantGaramond', 'Cormorant', 'Manrope']) {
      expect(_hits(lib, name), isEmpty, reason: name);
      expect(File('pubspec.yaml').readAsStringSync(), isNot(contains(name)));
    }
    final fonts = Directory('assets/fonts')
        .listSync()
        .map((f) => f.uri.pathSegments.last)
        .where((n) => n.startsWith('Cormorant') || n.startsWith('Manrope'));
    expect(fonts, isEmpty);
  });

  test('the alias tokens and old type constants are gone', () {
    final sources = {...lib, ..._sources('test')}
      ..remove('test/ui/sweep_test.dart');
    for (final alias in [
      'MeskColors.parchment',
      'MeskColors.surfaceBorder',
      'MeskColors.divider',
      'MeskColors.navBg',
      'MeskColors.chipSelected',
      'MeskColors.giltDeep',
      'MeskColors.giltShade',
      'MeskColors.accentHover',
      'MeskType.serif',
      'MeskType.sans',
    ]) {
      expect(
        _hits(sources, RegExp('${RegExp.escape(alias)}\\b')),
        isEmpty,
        reason: alias,
      );
    }
    final theme = lib['lib/ui/theme.dart']!;
    for (final name in [
      'parchment',
      'surfaceBorder',
      'divider',
      'navBg',
      'chipSelected',
      'giltDeep',
      'giltShade',
      'accentHover',
      'serif',
      'sans',
    ]) {
      expect(
        theme,
        isNot(contains(RegExp('static const (Color|String) $name\\b'))),
        reason: name,
      );
    }
  });

  test('no deprecated aliases are kept', () {
    expect(_hits(lib, '@Deprecated'), isEmpty);
  });
}
