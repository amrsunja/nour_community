import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nour/src/features/dua_wall/ui/widgets/dua_wall_widgets.dart';

Widget _wrap({required bool reduceMotion}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(size: const Size(393, 852), disableAnimations: reduceMotion),
    child: const DuaWallBackground(child: SizedBox.expand()),
  ),
);

void main() {
  testWidgets('gold dust blinks', (tester) async {
    await tester.pumpWidget(_wrap(reduceMotion: false));
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.hasRunningAnimations, isTrue);
    // Stop the 60 s loop before the test ends.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion keeps the stars still', (tester) async {
    await tester.pumpWidget(_wrap(reduceMotion: true));
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.hasRunningAnimations, isFalse);
  });
}
