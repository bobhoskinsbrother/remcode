import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remcode/adapter/composition.dart';
import 'package:xterm/xterm.dart';

class BenchAnswer {
  BenchAnswer(Map<String, dynamic> json)
      : exitCode = json['exitCode'] as int,
        stdout = json['stdout'] as String,
        stderr = json['stderr'] as String;

  final int exitCode;
  final String stdout;
  final String stderr;
}

class BenchClient {
  final HttpClient _http = HttpClient();

  Future<BenchAnswer> call(String path, [Map<String, String> query = const {}]) async {
    final request = await _http.getUrl(Uri.http('127.0.0.1:8787', path, query));
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    if (response.statusCode != 200) fail('Bench request $path failed ($body)');
    return BenchAnswer(jsonDecode(body) as Map<String, dynamic>);
  }

  Future<List<String>> tmuxSessions() async =>
      (await call('/tmux/ls')).stdout.split('\n').where((l) => l.trim().isNotEmpty).toList();
}

class Robot {
  Robot(this.tester, String name) : namespace = '$name-${DateTime.now().microsecondsSinceEpoch}' {
    addTearDown(() => bench.call('/tmux/reset'));
  }

  final WidgetTester tester;
  final String namespace;
  final BenchClient bench = BenchClient();

  static const host = '10.0.2.2';
  static const port = '2222';
  static const user = 'owner';
  static const password = 'hunter2';
  static const sessionPrefix = 'session-$host:$port/';

  Future<void> launch() async {
    tester.testTextInput.register();
    addTearDown(tester.testTextInput.unregister);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(await Composition.forDevice(namespace: namespace).app());
    await waitFor(find.byWidgetPredicate((w) =>
        w.key == const ValueKey('floating-button') || w.key == const ValueKey('fingerprint-prompt')));
  }

  Future<void> settle([Duration upTo = const Duration(milliseconds: 600)]) async {
    final end = DateTime.now().add(upTo);
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 100));
      if (!tester.binding.hasScheduledFrame) break;
    }
  }

  Future<void> _confirmVault({bool saving = false}) async {
    final prompt = (await bench.call('/vault-prompt')).stdout;
    if (prompt == 'vault' || (saving && prompt == 'fallback')) {
      expect((await bench.call('/pin')).exitCode, 0);
    }
  }

  Future<void> waitFor(Finder finder, {Duration upTo = const Duration(seconds: 12), bool saving = false, bool absent = false}) async {
    final end = DateTime.now().add(upTo);
    var checkVault = DateTime.now().add(const Duration(seconds: 2));
    while (DateTime.now().isBefore(end)) {
      if (finder.evaluate().isEmpty == absent) return;
      if (DateTime.now().isAfter(checkVault)) {
        await _confirmVault(saving: saving);
        checkVault = DateTime.now().add(const Duration(seconds: 3));
      }
      await tester.pump(const Duration(milliseconds: 100));
    }
    fail(absent ? 'still showing $finder' : 'never saw $finder');
  }

  Future<void> tapKey(String key) async {
    await waitFor(find.byKey(ValueKey(key)));
    await tester.ensureVisible(find.byKey(ValueKey(key)));
    await tester.pump();
    await tester.tap(find.byKey(ValueKey(key)));
    await settle();
  }

  Future<void> type(String key, String text) async {
    await waitFor(find.byKey(ValueKey(key)));
    await tester.enterText(find.byKey(ValueKey(key)), text);
    await tester.pump(const Duration(milliseconds: 70));
  }

  Future<void> scanFingerprint() async {
    await Future<void>.delayed(const Duration(seconds: 1));
    await bench.call('/fingerprint');
    await settle();
  }

  Future<void> addFirstSession({
    String name = 'api',
    String command = 'claude',
    bool usePreset = false,
    String folder = '~/Code/api',
    String loginPassword = password,
    bool expectTerminal = true,
  }) async {
    await tapKey('floating-button');
    await tapKey('new-host');
    await type('host-label', 'Bench');
    await type('host-hostname', host);
    await type('host-username', user);
    await type('host-port', port);
    await tapKey('host-save');
    await type('password-field', loginPassword);
    await tapKey('password-submit');
    await scanFingerprint();
    await waitFor(find.byKey(const ValueKey('session-name')), saving: true, upTo: const Duration(seconds: 25));
    await type('session-name', name);
    if (usePreset) {
      final chip = find.widgetWithText(ActionChip, command);
      expect(chip, findsOneWidget);
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await settle();
      expect(tester.widget<TextField>(find.byKey(const ValueKey('session-command'))).controller!.text, command);
    } else {
      await type('session-command', command);
    }
    await type('session-folder', folder);
    await tapKey('session-add');
    if (!expectTerminal) return;
    await waitFor(find.byKey(const ValueKey('terminal')));
    await waitForClients(name, 1);
    await settle();
  }

  Future<String> screenText({bool visible = false}) async {
    if (!visible) return (await bench.call('/tmux/capture', {'name': currentSession})).stdout;
    final terminal = tester.widget<TerminalView>(find.byType(TerminalView)).terminal;
    final buffer = terminal.buffer;
    return buffer.getText(BufferRangeLine(
      CellOffset(0, buffer.height - terminal.viewHeight),
      CellOffset(terminal.viewWidth - 1, buffer.height - 1),
    ));
  }

  String currentSession = 'api';

  Future<void> waitForScreen(String text, {Duration upTo = const Duration(seconds: 12), bool visible = false, int occurrences = 1}) async {
    final end = DateTime.now().add(upTo);
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 250));
      if (text.allMatches(await screenText(visible: visible)).length >= occurrences) return;
    }
    fail('the session never showed "$text"');
  }

  Future<void> waitForClients(String name, int count) async {
    final end = DateTime.now().add(const Duration(seconds: 30));
    var checkVault = DateTime.now().add(const Duration(seconds: 2));
    while (DateTime.now().isBefore(end)) {
      final result = await bench.call('/tmux/clients', {'name': name});
      if (result.exitCode == 0 && result.stdout.trim() == '$count') return;
      if (count > 0 && DateTime.now().isAfter(checkVault)) {
        await _confirmVault();
        checkVault = DateTime.now().add(const Duration(seconds: 3));
      }
      await tester.pump(const Duration(milliseconds: 150));
    }
    fail('expected $count attached clients on $name');
  }

  Future<void> waitForScreenAwake(bool awake) async {
    final end = DateTime.now().add(const Duration(seconds: 5));
    while (DateTime.now().isBefore(end)) {
      final window = await bench.call('/app/window');
      final flags = RegExp(r'\bfl=([^\n]*)').firstMatch(window.stdout)?.group(1);
      if (window.exitCode == 0 && flags != null && flags.contains('KEEP_SCREEN_ON') == awake) return;
      await tester.pump(const Duration(milliseconds: 150));
    }
    fail('expected KEEP_SCREEN_ON to be $awake on the remcode window');
  }

  Future<void> waitForEnd(String name) async {
    for (var attempt = 0; attempt < 30; attempt++) {
      if (!(await bench.tmuxSessions()).contains(name)) return;
      await tester.pump(const Duration(milliseconds: 200));
    }
    fail('$name still running after confirming End');
  }

  Future<void> typeInTerminal(String text) async {
    await tester.tap(find.byKey(const ValueKey('terminal')));
    await tester.pump();
    tester.testTextInput.enterText('${tester.testTextInput.editingState?['text'] ?? ''}$text');
    await settle();
  }
}
