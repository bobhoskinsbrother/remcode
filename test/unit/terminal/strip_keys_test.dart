import 'package:glados/glados.dart';
import 'package:remcode/domain/strip_keys.dart';

StripKey key(String label) => StripKeys.standard().firstWhere((k) => k.label == label);

void main() {
  group('the strip', () {
    test('holds the short set plus Ctrl and the arrows: ten keys', () {
      expect(StripKeys.standard().map((k) => k.label),
          ['Ctrl', 'Esc', '⇧Tab', '↑', '↓', '⏎', '^C', 'Tab', '←', '→']);
    });

    test('keys are told apart by what they are', () {
      final keys = StripKeys.standard();
      expect(keys.toSet(), hasLength(10));
      expect(key('Esc'), key('Esc'));
      expect(key('Esc'), isNot(key('Tab')));
    });

    test('only Ctrl is a modifier', () {
      expect(StripKeys.standard().where((k) => k.isModifier).map((k) => k.label), ['Ctrl']);
    });
  });

  group('AStripKeySendsItsKey', () {
    final normal = CursorKeys.normal;
    final application = CursorKeys.application;

    test('Esc sends escape', () => expect(key('Esc').sequence(normal, ctrl: false), '\x1b'));
    test('Shift+Tab sends back-tab', () => expect(key('⇧Tab').sequence(normal, ctrl: false), '\x1b[Z'));
    test('Enter sends carriage return', () => expect(key('⏎').sequence(normal, ctrl: false), '\r'));
    test('Ctrl+C sends ETX', () => expect(key('^C').sequence(normal, ctrl: false), '\x03'));
    test('Tab sends tab', () => expect(key('Tab').sequence(normal, ctrl: false), '\t'));

    test('arrows send CSI in normal cursor mode', () {
      expect(key('↑').sequence(normal, ctrl: false), '\x1b[A');
      expect(key('↓').sequence(normal, ctrl: false), '\x1b[B');
      expect(key('→').sequence(normal, ctrl: false), '\x1b[C');
      expect(key('←').sequence(normal, ctrl: false), '\x1b[D');
    });

    test('arrows send SS3 in the application cursor mode a program asked for', () {
      expect(key('↑').sequence(application, ctrl: false), '\x1bOA');
      expect(key('↓').sequence(application, ctrl: false), '\x1bOB');
      expect(key('→').sequence(application, ctrl: false), '\x1bOC');
      expect(key('←').sequence(application, ctrl: false), '\x1bOD');
    });

    test('arrows with Ctrl held send the ctrl-modified form', () {
      expect(key('←').sequence(normal, ctrl: true), '\x1b[1;5D');
      expect(key('→').sequence(application, ctrl: true), '\x1b[1;5C');
    });

    test('keys with no ctrl form send themselves with Ctrl held', () {
      expect(key('Esc').sequence(normal, ctrl: true), '\x1b');
      expect(key('⏎').sequence(normal, ctrl: true), '\r');
    });
  });

  group('TappingCtrlHoldsOrReleasesIt', () {
    test('tapping Ctrl holds it, and tapping again lets go', () {
      final latch = CtrlLatch();

      latch.toggle();
      expect(latch.held, isTrue);
      latch.toggle();
      expect(latch.held, isFalse);
    });

    test('tapping any other strip key does not hold Ctrl', () {
      final latch = CtrlLatch();
      for (final key in StripKeys.standard().where((k) => !k.isModifier)) {
        latch.keyTapped(key);
      }

      expect(latch.held, isFalse);
    });
  });

  group('AHeldCtrlAppliesToTheNextKeyOnly', () {
    for (final (typed, sent) in [
      ('r', '\x12'),
      ('R', '\x12'),
      ('c', '\x03'),
      ('a', '\x01'),
      ('z', '\x1a'),
      ('[', '\x1b'),
      ('\\', '\x1c'),
      (']', '\x1d'),
      ('?', '\x7f'),
      (' ', '\x00'),
      ('@', '\x00'),
    ]) {
      test('Ctrl+${typed == ' ' ? 'space' : typed} sends ${sent.codeUnitAt(0)}', () {
        final latch = CtrlLatch()..toggle();

        expect(latch.typed(typed), sent);
        expect(latch.held, isFalse);
      });
    }

    test('without Ctrl held, nothing is turned into a control character', () {
      expect(CtrlLatch().typed('r'), 'r');
    });

    test('Ctrl on text with no control character does not turn it into one', () {
      expect((CtrlLatch()..toggle()).typed('1'), '1');
    });

    test('the key after that is sent plainly', () {
      final latch = CtrlLatch()..toggle();
      latch.typed('r');

      expect(latch.typed('r'), 'r');
    });
  });

  group('AModifierWithNoMeaningSendsTheTextAsItIs', () {
    test('without Ctrl held, text is not touched', () {
      expect(CtrlLatch().typed('é'), 'é');
    });

    test('a letter with Ctrl held is not sent as it is', () {
      expect((CtrlLatch()..toggle()).typed('r'), isNot('r'));
    });

    for (final text in ['1', 'é', 'hello', '😀', '']) {
      test('Ctrl on "$text" sends it as it is and lets go', () {
        final latch = CtrlLatch()..toggle();

        expect(latch.typed(text), text);
        expect(latch.held, isFalse);
      });
    }
  });

  group('TypingGoesToTmux', () {
    Glados(any.letterOrDigits).test('without Ctrl, typing is sent exactly as typed', (text) {
      expect(CtrlLatch().typed(text), text);
    });
  });
}
