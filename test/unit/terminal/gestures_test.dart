import 'package:glados/glados.dart';
import 'package:remcode/domain/gestures.dart';
import 'package:remcode/domain/strip_layout.dart';
import 'package:remcode/domain/text_size.dart';

void main() {
  group('config defaults', () {
    test('text is 13 points by default, between 8 and 24', () {
      expect(TextSize.standard().points, 13);
      expect(TextSize.smallest, 8);
      expect(TextSize.largest, 24);
    });

    test('a touch must move 12 pixels to be a scroll', () {
      expect(SwipeReader.thresholdInPixels, 12);
    });

    test('no strip key is smaller than 48dp', () {
      expect(StripLayout.smallestKeyInDp, 48);
    });
  });

  group('ASmallMovementIsATap', () {
    for (final (moved, scrolls) in [(11.0, false), (12.0, true), (13.0, true), (-11.0, false), (-12.0, true)]) {
      test('a touch moving ${moved}px ${scrolls ? 'is' : 'is not'} a scroll', () {
        final reader = SwipeReader(lineHeightInPixels: 20);

        reader.moved(moved);

        expect(reader.isScroll, scrolls);
      });
    }

    test('a tap sends no wheel steps', () {
      expect(SwipeReader(lineHeightInPixels: 20).moved(11), 0);
    });
  });

  group('ASwipeIsSentAsTheMouseWheel', () {
    test('dragging down goes back, one wheel step per line height', () {
      final reader = SwipeReader(lineHeightInPixels: 20);

      expect(reader.moved(12) + reader.moved(28), 2);
    });

    test('dragging up goes forward', () {
      final reader = SwipeReader(lineHeightInPixels: 20);

      expect(reader.moved(-40), -2);
    });

    test('exactly one line height is one step; zero lines is none', () {
      expect(SwipeReader(lineHeightInPixels: 20).moved(20), 1);
      expect(SwipeReader(lineHeightInPixels: 20).moved(0), 0);
    });

    test('a slow drag adds up rather than being lost', () {
      final reader = SwipeReader(lineHeightInPixels: 20);
      var steps = 0;
      for (var i = 0; i < 40; i++) {
        steps += reader.moved(1);
      }
      expect(steps, 2);
    });

    test('wheel steps are sent as SGR mouse wheel events at the touch', () {
      expect(MouseWheel(steps: 2, column: 5, row: 9).sequence, '\x1b[<64;5;9M\x1b[<64;5;9M');
      expect(MouseWheel(steps: -1, column: 1, row: 1).sequence, '\x1b[<65;1;1M');
      expect(MouseWheel(steps: 0, column: 1, row: 1).sequence, '');
    });

    test('a swipe never becomes arrow keys', () {
      expect(MouseWheel(steps: 3, column: 1, row: 1).sequence, isNot(contains('\x1b[A')));
      expect(MouseWheel(steps: -3, column: 1, row: 1).sequence, isNot(contains('\x1b[B')));
    });

    Glados(any.list(any.doubleInRange(-50, 50))).test('the steps of a drag never exceed its distance in lines',
        (moves) {
      final reader = SwipeReader(lineHeightInPixels: 20);
      var steps = 0;
      for (final m in moves) {
        steps += reader.moved(m);
      }
      final distance = moves.fold(0.0, (a, b) => a + b);
      expect(steps.abs(), lessThanOrEqualTo((distance.abs() / 20).ceil() + 1));
    });
  });

  group('PinchingZoomsTheText', () {
    for (final (from, scale, to) in [
      (13.0, 2.0, 24.0),
      (12.0, 2.0, 24.0),
      (24.0, 1.004, 24.0),
      (13.0, 0.5, 8.0),
      (8.0, 0.99, 8.0),
      (16.0, 0.5, 8.0),
      (10.0, 1.5, 15.0),
    ]) {
      test('$from points pinched by $scale is $to', () {
        expect(TextSize(from).pinched(scale).points, closeTo(to, 0.001));
      });
    }

    test('7.9 and 24.1 are clamped to the range', () {
      expect(TextSize(7.9).points, 8);
      expect(TextSize(24.1).points, 24);
    });
  });

  group('TheFontStaysInRange', () {
    Glados(any.list(any.doubleInRange(0.1, 10))).test('no run of pinches leaves the range', (scales) {
      var size = TextSize.standard();
      for (final s in scales) {
        size = size.pinched(s);
        expect(size.points, inInclusiveRange(8, 24));
      }
    });
  });

  group('TheStripFillsTheWidthWhenItsKeysFit', () {
    test('ten keys on a 480dp screen share it equally', () {
      final layout = StripLayout(screenWidthInDp: 480, keyCount: 10);

      expect(layout.scrolls, isFalse);
      expect(layout.keyWidthInDp, 48);
    });

    test('ten keys on a 900dp landscape screen share it equally', () {
      expect(StripLayout(screenWidthInDp: 900, keyCount: 10).keyWidthInDp, 90);
    });

    test('keys that do not fit do not shrink to fill the width', () {
      expect(StripLayout(screenWidthInDp: 412, keyCount: 10).keyWidthInDp, isNot(41.2));
    });
  });

  group('TheStripScrollsWhenItsKeysDoNotFit', () {
    test('ten keys on a 479dp screen keep 48dp and scroll', () {
      final layout = StripLayout(screenWidthInDp: 479, keyCount: 10);

      expect(layout.scrolls, isTrue);
      expect(layout.keyWidthInDp, 48);
    });

    test('a Pixel 8 in portrait, 412dp, scrolls', () {
      expect(StripLayout(screenWidthInDp: 412, keyCount: 10).scrolls, isTrue);
    });

    test('keys that fit at 481dp do not scroll', () {
      expect(StripLayout(screenWidthInDp: 481, keyCount: 10).scrolls, isFalse);
    });
  });

  group('NoStripKeyIsSmallerThanATouchTarget', () {
    Glados2(any.intInRange(200, 2000), any.intInRange(1, 20)).test('every width keeps every key at least 48dp',
        (width, keys) {
      final layout = StripLayout(screenWidthInDp: width.toDouble(), keyCount: keys);

      expect(layout.keyWidthInDp, greaterThanOrEqualTo(48));
      expect(layout.keyHeightInDp, greaterThanOrEqualTo(48));
    });
  });
}
