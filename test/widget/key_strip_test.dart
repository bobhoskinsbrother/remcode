import 'dart:ui' show Tristate;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remcode/adapter/ui/key_strip.dart';
import 'package:remcode/adapter/ui/theme.dart';
import 'package:remcode/domain/strip_keys.dart';

Widget strip({bool ctrlHeld = false, void Function(StripKey)? onKey}) => MaterialApp(
      theme: RemcodeTheme.light(),
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: KeyStrip(keys: StripKeys.standard(), ctrlHeld: ctrlHeld, onKey: onKey ?? (_) {}),
        ),
      ),
    );

Future<void> atWidth(WidgetTester tester, double width, {double height = 800}) async {
  tester.view.physicalSize = Size(width, height) * tester.view.devicePixelRatio;
  addTearDown(tester.view.resetPhysicalSize);
}

void main() {
  group('NoStripKeyIsSmallerThanATouchTarget', () {
    for (final width in [320.0, 393.0, 412.0, 479.0, 480.0, 900.0]) {
      testWidgets('at ${width}dp every key is at least 48dp wide and tall', (tester) async {
        await atWidth(tester, width);
        await tester.pumpWidget(strip());

        for (final key in StripKeys.standard()) {
          final size = tester.getSize(find.byKey(ValueKey('strip-${key.label}')));
          expect(size.width, greaterThanOrEqualTo(48), reason: key.label);
          expect(size.height, greaterThanOrEqualTo(48), reason: key.label);
        }
      });
    }

    testWidgets('meets Android\'s tap target guideline', (tester) async {
      await atWidth(tester, 412);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(strip());

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      handle.dispose();
    });
  });

  group('TheStripFillsTheWidthWhenItsKeysFit', () {
    testWidgets('at 480dp the ten keys fill the width exactly', (tester) async {
      await atWidth(tester, 480);
      await tester.pumpWidget(strip());

      expect(tester.getSize(find.byKey(const ValueKey('strip-Ctrl'))).width, 48);
      expect(find.byType(Scrollable), findsNothing);
    });
  });

  group('TheStripScrollsWhenItsKeysDoNotFit', () {
    testWidgets('at 412dp the strip scrolls sideways, Ctrl and Esc visible first', (tester) async {
      await atWidth(tester, 412);
      await tester.pumpWidget(strip());

      expect(find.byType(Scrollable), findsOneWidget);
      expect(tester.getTopLeft(find.byKey(const ValueKey('strip-Ctrl'))).dx, 0);
      expect(tester.getTopLeft(find.byKey(const ValueKey('strip-→'))).dx, greaterThan(412 - 48));
    });
  });

  group('TheStripIsDesignedNotBolted', () {
    testWidgets('a held Ctrl looks held', (tester) async {
      await tester.pumpWidget(strip(ctrlHeld: true));

      final semantics = tester.getSemantics(find.byKey(const ValueKey('strip-Ctrl')));
      expect(semantics.flagsCollection.isToggled, Tristate.isTrue);
    });

    testWidgets('every key has a label a screen reader can say', (tester) async {
      await tester.pumpWidget(strip());

      for (final key in StripKeys.standard()) {
        expect(tester.getSemantics(find.byKey(ValueKey('strip-${key.label}'))).label, isNotEmpty);
      }
    });

    testWidgets('a tap sends the key', (tester) async {
      final tapped = <String>[];
      await atWidth(tester, 900);
      await tester.pumpWidget(strip(onKey: (k) => tapped.add(k.label)));

      await tester.tap(find.byKey(const ValueKey('strip-Esc')));

      expect(tapped, ['Esc']);
    });

    testWidgets('golden: the strip at Pixel 8 width', (tester) async {
      await atWidth(tester, 412, height: 120);
      await tester.pumpWidget(strip());

      await expectLater(find.byType(KeyStrip), matchesGoldenFile('goldens/strip_412.png'));
    });

    testWidgets('golden: the strip with Ctrl held', (tester) async {
      await atWidth(tester, 480, height: 120);
      await tester.pumpWidget(strip(ctrlHeld: true));

      await expectLater(find.byType(KeyStrip), matchesGoldenFile('goldens/strip_ctrl_held.png'));
    });
  });
}
