import 'package:flutter_test/flutter_test.dart';
import 'package:remcode/adapter/ui/terminal_prompt.dart';
import 'package:xterm/xterm.dart';

void main() {
  int steps(String output, int x, int y, {int columns = 30}) {
    final terminal = Terminal()
      ..resize(columns, 10)
      ..write(output);
    return TerminalPrompt(terminal).stepsTo(CellOffset(x, y));
  }

  group('TappingTheTerminalPositionsTheCursor', () {
    test('a wide character takes one arrow and the second cell maps to its start', () {
      expect(steps('> a界b', 3, 0), -2);
      expect(steps('> a界b', 4, 0), -2);
      expect(steps('> a界b\x1b[3D', 6, 0), 2);
    });

    test('wrapped text takes no extra arrow at the break', () {
      expect(steps('> 123456abcd', 6, 0, columns: 8), -6);
      expect(steps('> 123456abcd\x1b[1;7H', 2, 1, columns: 8), 4);
    });

    test('a newline takes one arrow and a tap past the text stops at its end', () {
      expect(steps('bash-5.2\$ abc\r\nsecond', 11, 0), -9);
      expect(steps('bash-5.2\$ abc\r\nsecond\x1b[1;12H', 20, 1), 9);
      expect(steps('> abc\r\n\r\nxyz', 3, 0), -7);
    });

    test('prompt markers and continuation padding are not editable characters', () {
      expect(steps('❯ first\r\n  second', 4, 0), -10);
      expect(steps('› first\r\n  second\x1b[1;5H', 4, 1), 6);
      expect(steps('› first', 0, 0), -5);
    });

    test('old output, another prompt and blank space below send nothing', () {
      expect(steps('> old\r\nanswer\r\n> current', 3, 1), 0);
      expect(steps('> old\r\nanswer\r\n> current', 3, 0), 0);
      expect(steps('> current', 0, 5), 0);
      expect(steps('> current', 20, 0), 0);
      expect(steps('❯ current\r\n──────────\r\n status\x1b[1;5H', 3, 2), 0);
      expect(steps('12345678\r\n> now', 5, 0, columns: 8), 0);
    });

    test('a custom prompt can span the rows edited on this device', () {
      final terminal = Terminal()..write('output\r\ncustom: ');
      final prompt = TerminalPrompt(terminal);
      prompt.typed('first');
      terminal.write('first\r\nsecond');
      expect(prompt.stepsTo(const CellOffset(9, 1)), -11);
      expect(prompt.stepsTo(const CellOffset(3, 0)), 0);
      terminal.write('\x1b[2;10H');
      expect(prompt.stepsTo(const CellOffset(2, 2)), 7);
      prompt.typed('\r');
      terminal.write('\r\ncustom: ');
      expect(prompt.stepsTo(const CellOffset(9, 1)), 0);
    });
  });
}
