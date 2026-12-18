import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remcode/adapter/ui/terminal_keyboard.dart';

void main() {
  late List<String> sent;
  late TerminalKeyboard keyboard;

  Future<String> open(WidgetTester tester) async {
    sent = [];
    keyboard = TerminalKeyboard(sent.add);
    addTearDown(keyboard.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Focus(focusNode: keyboard.focus, autofocus: true, child: const SizedBox.expand()),
    ));
    await tester.pump();
    return tester.testTextInput.editingState!['text'] as String;
  }

  testWidgets('hiding and reopening the keyboard keeps terminal focus and sends no extra keys', (tester) async {
    final initial = await open(tester);
    final input = tester.testTextInput;
    input.enterText('${initial}echo ');
    await tester.pump();
    keyboard.hide();
    await tester.pump();
    expect(input.isVisible, isFalse);
    expect(keyboard.focus.hasPrimaryFocus, isTrue);
    keyboard.show();
    await tester.pump();
    expect(input.isVisible, isTrue);
    input.enterText('${initial}hello');
    await tester.pump();
    expect(sent, ['echo ', 'hello']);
  });

  testWidgets('a composing word, its confirmation and the next word are sent once', (tester) async {
    final initial = await open(tester);
    final input = tester.testTextInput;
    final word = '${initial}hello';
    input.updateEditingValue(TextEditingValue(
      text: word,
      selection: TextSelection.collapsed(offset: word.length),
      composing: TextRange(start: initial.length, end: word.length),
    ));
    await tester.pump();
    input.enterText(word);
    await tester.pump();
    input.enterText('$word world');
    await tester.pump();
    await input.receiveAction(TextInputAction.done);
    expect(sent.join(), 'hello world\r');
    expect(input.editingState!['text'], initial);
  });

  testWidgets('choosing a different word replaces the changed suffix only', (tester) async {
    final initial = await open(tester);
    tester.testTextInput.enterText('${initial}run tests');
    await tester.pump();
    tester.testTextInput.enterText('${initial}run test');
    await tester.pump();
    tester.testTextInput.enterText('${initial}run text');
    await tester.pump();
    expect(sent.join(), 'run tests\x7f\x7f\x7fxt');
  });

  testWidgets('backspace works on text typed before the keyboard opened', (tester) async {
    final initial = await open(tester);
    tester.testTextInput.enterText('');
    await tester.pump();
    expect(sent, ['\x7f']);
    expect(tester.testTextInput.editingState!['text'], initial);
  });

  testWidgets('the next word after a strip key does not erase the previous command', (tester) async {
    final initial = await open(tester);
    tester.testTextInput.enterText('${initial}echo test');
    await tester.pump();
    keyboard.reset();
    tester.testTextInput.enterText('${initial}next');
    await tester.pump();
    expect(sent, ['echo test', 'next']);
  });
}
