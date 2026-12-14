import 'package:material_ui/material_ui.dart';

/// The keyboard order of a form's text fields: "next" moves straight to the
/// following field (past switches, chips and rows in between), and the last
/// field says "done". Set [keys] on every build, in visual order; a field
/// that is not listed (a read-only one) keeps the platform defaults.
class FieldOrder {
  final Map<String, FocusNode> _nodes = {};

  /// The editable fields, in visual order.
  List<String> keys = const [];

  FocusNode node(String key) =>
      _nodes.putIfAbsent(key, () => FocusNode(debugLabel: key));

  TextInputAction? action(String key) {
    final i = keys.indexOf(key);
    if (i < 0) return null;
    return i == keys.length - 1 ? TextInputAction.done : TextInputAction.next;
  }

  /// Moves focus to the field after [key]; null for the last field, which
  /// then closes the keyboard as "done" does.
  VoidCallback? onEditingComplete(String key) {
    final i = keys.indexOf(key);
    if (i < 0 || i == keys.length - 1) return null;
    final next = keys[i + 1];
    return () => node(next).requestFocus();
  }

  void dispose() {
    for (final n in _nodes.values) {
      n.dispose();
    }
  }
}
