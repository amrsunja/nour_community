import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nour/src/features/dua_wall/domain/dua_wall_prefix.dart';

TextEditingValue v(String text, [int? cursor]) => TextEditingValue(
  text: text,
  selection: TextSelection.collapsed(offset: cursor ?? text.length),
);

void main() {
  const prefix = DuaWallPrefix('May Allah');

  group('first keystroke', () {
    test('inserts the prefix before what was typed, cursor at the end', () {
      var inserted = 0;
      final f = DuaWallPrefixFormatter(prefix, onInserted: () => inserted++);
      final out = f.formatEditUpdate(const TextEditingValue(), v('G'));
      expect(out.text, 'May Allah g');
      expect(out.selection, const TextSelection.collapsed(offset: 11));
      expect(inserted, 1);
    });

    test('a pasted text that already starts with the prefix is not doubled', () {
      final f = DuaWallPrefixFormatter(prefix);
      expect(
        f.formatEditUpdate(const TextEditingValue(), v('may Allah ease our exams')).text,
        'May Allah ease our exams',
      );
    });

    test('blank input keeps the field empty (hint stays)', () {
      final f = DuaWallPrefixFormatter(prefix);
      expect(f.formatEditUpdate(const TextEditingValue(), v('  ')).text, '');
    });
  });

  group('prefix is locked', () {
    final f = DuaWallPrefixFormatter(prefix);
    final old = v('May Allah grant');

    test('backspace into the prefix is rejected', () {
      expect(f.formatEditUpdate(old, v('May Allahgrant', 9)), old);
      expect(f.formatEditUpdate(old, v('May Alla grant', 8)), old);
    });

    test('typing over the prefix is rejected', () {
      expect(f.formatEditUpdate(old, v('Maybe Allah grant')), old);
      expect(f.formatEditUpdate(old, v('grant')), old);
    });

    test('editing the user part is allowed, selection kept after the prefix', () {
      final out = f.formatEditUpdate(old, v('May Allah grant us', 18));
      expect(out.text, 'May Allah grant us');
      final clamped = f.formatEditUpdate(
        old,
        const TextEditingValue(text: 'May Allah grant us', selection: TextSelection(baseOffset: 0, extentOffset: 18)),
      );
      expect(clamped.selection, const TextSelection(baseOffset: 10, extentOffset: 18));
    });
  });

  test('user part', () {
    expect(prefix.userPart('May Allah grant us'), 'grant us');
    expect(prefix.userPart('something else'), 'something else');
  });
}
