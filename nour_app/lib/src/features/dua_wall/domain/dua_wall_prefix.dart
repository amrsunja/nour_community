import 'package:flutter/services.dart';

/// The fixed opening of every dua ("May Allah", "Qu'Allah", "اللهم"…), in
/// the dua's language. It is inserted when the user starts typing and can't
/// be removed or edited: only the text after it belongs to the user.
class DuaWallPrefix {
  const DuaWallPrefix(this.words);

  /// e.g. `May Allah` (no trailing space).
  final String words;

  /// What the dua text actually starts with.
  String get lead => '$words ';

  int get length => lead.length;

  bool isIn(String text) => text.startsWith(lead);

  /// The part the user wrote.
  String userPart(String text) => isIn(text) ? text.substring(length) : text;

  /// Text typed into an empty field → `lead + typed`. A typed or pasted
  /// opening that repeats the prefix is not doubled.
  String insertInto(String typed) {
    var rest = typed.trimLeft();
    if (rest.toLowerCase().startsWith(words.toLowerCase())) {
      rest = rest.substring(words.length).trimLeft();
    } else if (rest.isNotEmpty) {
      // Every dua continues a sentence: "May Allah grant…", not "May Allah Grant…".
      rest = rest[0].toLowerCase() + rest.substring(1);
    }
    return lead + rest;
  }

  /// Keeps a selection out of the prefix.
  TextSelection clampSelection(TextSelection s) {
    if (!s.isValid) return s;
    int c(int o) => o < length ? length : o;
    return s.copyWith(baseOffset: c(s.baseOffset), extentOffset: c(s.extentOffset));
  }
}

/// Inserts [prefix] on the first keystroke and rejects any edit that would
/// touch it afterwards.
class DuaWallPrefixFormatter extends TextInputFormatter {
  DuaWallPrefixFormatter(this.prefix, {this.onInserted});

  final DuaWallPrefix prefix;

  /// Called once the prefix has just been added (to animate it).
  final VoidCallback? onInserted;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final had = prefix.isIn(oldValue.text);
    if (!had) {
      // Empty field: the hint is showing. First input brings the prefix in.
      if (newValue.text.trim().isEmpty) return const TextEditingValue();
      final text = prefix.insertInto(newValue.text);
      onInserted?.call();
      return TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
    if (!prefix.isIn(newValue.text)) return oldValue; // tried to change the prefix
    return newValue.copyWith(selection: prefix.clampSelection(newValue.selection));
  }
}
