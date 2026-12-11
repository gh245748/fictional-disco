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

/// The number [token] stands for: a literal, or a `const`/`final` declared in
/// [text]. Null when it is an expression.
double? _literal(String token, String text) {
  final n = double.tryParse(token);
  if (n != null) return n;
  final decl = RegExp('\\b${RegExp.escape(token)}\\s*=\\s*([0-9.]+)\\s*;')
      .firstMatch(text);
  return decl == null ? null : double.parse(decl.group(1)!);
}

/// The style expression around the argument at [at]: the callee before the
/// innermost open parenthesis (`MeskType.caption.copyWith`, `TextStyle`, ...)
/// and the argument list's text.
({String callee, String args}) _styleAt(String text, int at) {
  var depth = 0;
  var open = at;
  while (open > 0) {
    open--;
    final c = text[open];
    if (c == ')') depth++;
    if (c == '(') {
      if (depth == 0) break;
      depth--;
    }
  }
  var close = open + 1;
  depth = 0;
  while (close < text.length) {
    final c = text[close];
    if (c == '(') depth++;
    if (c == ')') {
      if (depth == 0) break;
      depth--;
    }
    close++;
  }
  final callee = RegExp(r'[\w.!]+$').stringMatch(text.substring(0, open)) ?? '';
  return (callee: callee, args: text.substring(open + 1, close));
}

const _pixelTokens = {
  'screenTitle',
  'sectionTitle',
  'bigNumber',
  'levelNumber',
  'titleItalic',
};

/// Whether the style built by [style] is provably Pixelify: a Pixelify
/// MeskType token (or a name in [text] bound to one), or a TextStyle whose
/// family is `MeskType.pixel`. Anything unknown counts as VT323.
bool _isPixelStyle(({String callee, String args}) style, String text) {
  final callee = style.callee;
  if (callee == 'TextStyle') {
    return RegExp(r'fontFamily:\s*(MeskType\.)?pixel\b').hasMatch(style.args);
  }
  if (!callee.endsWith('.copyWith')) return false;
  return _isPixelName(callee.substring(0, callee.length - 9), text, 0);
}

bool _isPixelName(String name, String text, int depth) {
  if (name.startsWith('MeskType.')) {
    return _pixelTokens.contains(name.substring(9));
  }
  if (depth > 4) return false;
  final decl = RegExp(
    '\\b${RegExp.escape(name)}\\s*=\\s*(const\\s+)?([\\w.]+)\\(?',
  ).firstMatch(text);
  if (decl == null) return false;
  final head = decl.group(2)!;
  if (head == 'TextStyle') {
    return _isPixelStyle(_styleAt(text, decl.end + 1), text);
  }
  if (head.endsWith('.copyWith')) {
    return _isPixelName(head.substring(0, head.length - 9), text, depth + 1);
  }
  return _isPixelName(head, text, depth + 1);
}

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

  test('VT323 text is never below 16 px; smaller sizes are Pixelify only', () {
    final bad = <String>[];
    for (final MapEntry(key: path, value: text) in lib.entries) {
      for (final m in RegExp(r'fontSize:\s*([\w.]+)').allMatches(text)) {
        final size = _literal(m.group(1)!, text);
        if (size == null || size >= 16) continue;
        if (_isPixelStyle(_styleAt(text, m.start), text)) continue;
        final line = '\n'.allMatches(text.substring(0, m.start)).length + 1;
        bad.add('$path:$line fontSize $size');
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
