import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Orientation;
import 'package:remcode/adapter/ui/changed_key_warning.dart';
import 'package:remcode/adapter/ui/empty_screen.dart';
import 'package:remcode/adapter/ui/end_confirmation.dart';
import 'package:remcode/adapter/ui/message_box_sheet.dart';
import 'package:remcode/adapter/ui/password_field.dart';
import 'package:remcode/adapter/ui/session_list_sheet.dart';
import 'package:remcode/adapter/ui/terminal_chrome.dart';
import 'package:remcode/adapter/ui/theme.dart';
import 'package:remcode/application/session_switcher.dart';
import 'package:remcode/domain/connection_state.dart';
import 'package:remcode/domain/title_bar.dart';

Widget app(Widget child) => MaterialApp(theme: RemcodeTheme.light(), home: Scaffold(body: child));

void main() {
  test('the app and terminal have light backgrounds with contrasting text', () {
    final app = RemcodeTheme.light();
    final terminal = const TerminalColours().theme;
    expect(app.brightness, Brightness.light);
    expect(app.scaffoldBackgroundColor.computeLuminance(), greaterThan(0.8));
    expect(terminal.background.computeLuminance(), greaterThan(0.8));
    expect((terminal.green.computeLuminance() + 0.05) / (terminal.black.computeLuminance() + 0.05), greaterThanOrEqualTo(4.5));
    for (final ink in [terminal.foreground, terminal.red, terminal.green, terminal.blue, terminal.yellow,
      terminal.magenta, terminal.cyan, terminal.brightBlack]) {
      expect((terminal.background.computeLuminance() + 0.05) / (ink.computeLuminance() + 0.05), greaterThanOrEqualTo(4.5));
    }
  });

  group('AnEmptyAppPointsAtTheButton', () {
    testWidgets('the empty screen says to tap the button to add a new session, and shows the button', (tester) async {
      await tester.pumpWidget(MaterialApp(theme: RemcodeTheme.light(), home: EmptyScreen(onAdd: () {})));

      expect(find.text('Tap the button to add a new session'), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsOneWidget);
      expect(find.text('New session'), findsOneWidget);
    });

    testWidgets('a detached session can be reopened without navigating through setup', (tester) async {
      var opened = false;
      await tester.pumpWidget(MaterialApp(
        theme: RemcodeTheme.light(),
        home: EmptyScreen(onAdd: () {}, lastSession: 'api · Laptop', onResume: () => opened = true),
      ));
      expect(find.text('Sessions'), findsOneWidget);
      expect(find.text('New session'), findsNothing);
      await tester.tap(find.text('Open session'));
      expect(opened, isTrue);
    });

    testWidgets('golden: the empty screen', (tester) async {
      await tester.pumpWidget(MaterialApp(theme: RemcodeTheme.light(), home: EmptyScreen(onAdd: () {})));

      await expectLater(find.byType(EmptyScreen), matchesGoldenFile('goldens/empty_screen.png'));
    });
  });

  group('ThePasswordIsNeverShown', () {
    testWidgets('a password field hides what is typed and turns off suggestions and autocorrect', (tester) async {
      await tester.pumpWidget(app(PasswordField(onSubmitted: (_) {})));

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.obscureText, isTrue);
      expect(field.enableSuggestions, isFalse);
      expect(field.autocorrect, isFalse);
    });
  });

  group('TheButtonShowsEverySessionAndAddNew', () {
    testWidgets('the list shows each session with its host, command and last connected, then add new', (tester) async {
      final list = SessionList(rows: [
        SessionRow(id: 'laptop/api', name: 'api', hostName: 'Laptop', command: 'claude', lastConnected: '3h ago'),
        SessionRow(id: 'desktop/web', name: 'web', hostName: 'Desktop', command: 'opencode', lastConnected: 'never'),
      ]);

      await tester.pumpWidget(app(SessionListSheet(list: list, onChoose: (_) {}, onAdd: () {}, onEdit: (_) {}, onDelete: (_) {}, onEnd: (_) {})));

      expect(find.text('api'), findsOneWidget);
      expect(find.textContaining('Laptop'), findsOneWidget);
      expect(find.textContaining('opencode'), findsOneWidget);
      expect(find.textContaining('never'), findsOneWidget);
      expect(find.text('Add new session'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Add new session')).dy, greaterThan(tester.getTopLeft(find.text('web')).dy));
    });

    testWidgets('rows with identical names on different hosts target the chosen host', (tester) async {
      final ended = <String>[];
      final chosen = <String>[];
      final list = SessionList(rows: [
        for (final host in ['Laptop', 'Desktop'])
          SessionRow(id: '$host/api', name: 'api', hostName: host, command: 'claude', lastConnected: 'never'),
      ]);
      await tester.pumpWidget(app(SessionListSheet(list: list, onChoose: chosen.add, onAdd: () {}, onEdit: (_) {}, onDelete: (_) {}, onEnd: ended.add)));

      await tester.tap(find.textContaining('Laptop'));
      expect(chosen, ['Laptop/api']);
      await tester.longPress(find.textContaining('Desktop'));
      await tester.pumpAndSettle();

      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
      await tester.tap(find.text('End session'));
      expect(ended, ['Desktop/api']);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Desktop'));
      expect(chosen, ['Laptop/api', 'Desktop/api']);
    });
  });

  group('AChangedKeyStopsAndWarns', () {
    testWidgets('the warning speaks plainly and offers cancel or I reinstalled it', (tester) async {
      await tester.pumpWidget(app(const ChangedKeyWarning(hostName: 'Laptop')));

      expect(find.textContaining('not the computer that answered to Laptop before'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('I reinstalled it, trust the new one'), findsOneWidget);
      expect(find.textContaining('SHA256'), findsNothing);
    });
  });

  group('EndingAlwaysAsksFirst', () {
    testWidgets('the end confirmation defaults to keeping the session running', (tester) async {
      await tester.pumpWidget(app(const EndConfirmation(sessionNames: ['api'])));

      final keep = tester.widget<ButtonStyleButton>(find.ancestor(of: find.text('Keep it running'), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)));
      expect(keep, isA<FilledButton>());
      expect(find.text('End it'), findsOneWidget);
    });
  });

  group('SendingAComposedMessagePastesThenPressesEnter', () {
    testWidgets('the message box keeps autocorrect and suggestions on, and offers only Send', (tester) async {
      await tester.pumpWidget(app(MessageBoxSheet(draft: '', onSend: (_) {}, onDismissed: (_) {})));

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.autocorrect, isTrue);
      expect(field.enableSuggestions, isTrue);
      expect(field.maxLines, isNull);
      expect(find.text('Send'), findsOneWidget);
      expect(find.text('Insert'), findsNothing);
    });

    testWidgets('caret placement works in the message box by tapping', (tester) async {
      await tester.pumpWidget(app(MessageBoxSheet(draft: 'hello world', onSend: (_) {}, onDismissed: (_) {})));

      await tester.tapAt(tester.getTopLeft(find.byType(TextField)) + const Offset(20, 20));
      await tester.pump();

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.selection.isValid, isTrue);
    });
  });

  group('PortraitShowsTheTitleBar', () {
    testWidgets('upright, the title bar shows session, host and state', (tester) async {
      await tester.pumpWidget(app(TerminalChrome(
        bar: TitleBar(orientation: Orientation.portrait, sessionName: 'api', hostName: 'Laptop', state: Reconnecting()),
        child: const SizedBox.expand(),
      )));

      expect(find.text('api'), findsOneWidget);
      expect(find.textContaining('Laptop'), findsOneWidget);
      expect(find.textContaining('reconnecting'), findsOneWidget);
    });
  });

  group('LandscapeStillShowsTroubleOnTheTerminal', () {
    testWidgets('sideways there is no title bar, but reconnecting shows on the terminal', (tester) async {
      await tester.pumpWidget(app(TerminalChrome(
        bar: TitleBar(orientation: Orientation.landscape, sessionName: 'api', hostName: 'Laptop', state: Reconnecting()),
        child: const SizedBox.expand(),
      )));

      expect(find.text('api'), findsNothing);
      expect(find.textContaining('reconnecting'), findsOneWidget);
    });

    testWidgets('sideways and connected, nothing is shown over the terminal', (tester) async {
      await tester.pumpWidget(app(TerminalChrome(
        bar: TitleBar(orientation: Orientation.landscape, sessionName: 'api', hostName: 'Laptop', state: Connected()),
        child: const SizedBox.expand(),
      )));

      expect(find.textContaining('connected'), findsNothing);
    });
  });

  group('NothingIsDrawnUnderTheSystemsInsets', () {
    testWidgets('the terminal chrome keeps clear of the notch and gesture bar', (tester) async {
      tester.view.padding = const FakeViewPadding(top: 90, bottom: 60);
      addTearDown(tester.view.resetPadding);
      await tester.pumpWidget(app(TerminalChrome(
        bar: TitleBar(orientation: Orientation.portrait, sessionName: 'api', hostName: 'Laptop', state: Connected()),
        child: const SizedBox.expand(key: ValueKey('terminal')),
      )));

      final top = tester.getTopLeft(find.byKey(const ValueKey('terminal'))).dy;
      expect(top * tester.view.devicePixelRatio, greaterThanOrEqualTo(90));
    });
  });
}
