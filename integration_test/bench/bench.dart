import 'dart:convert';
import 'dart:io';

const container = 'remcode-e2e-host';
const appId = 'dev.remcode.remcode';

class Bench {
  Bench(this.device);

  final String device;

  Future<ProcessResult> adb(List<String> args) => Process.run('adb', ['-s', device, ...args]);

  bool pinFieldVisible(String xml) => xml.contains('resource-id="com.android.systemui:id/lockPassword"');

  Future<ProcessResult> asOwner(String command) =>
      Process.run('docker', ['exec', container, 'su', 'owner', '-c', command]);

  Future<ProcessResult> asRoot(String command) => Process.run('docker', ['exec', container, 'sh', '-c', command]);

  Future<String> answer(String path, Map<String, String> query) async {
    final name = query['name'] ?? '';
    final password = query[path == '/server/password' ? 'to' : 'password'] ?? '';
    if (!RegExp(r'^[a-zA-Z0-9_-]*$').hasMatch(name) ||
        !RegExp(r'^[a-zA-Z0-9_/-]*$').hasMatch(query['option'] ?? '') ||
        !RegExp(r'^~(/[a-zA-Z0-9_-]+)*$').hasMatch(query['folder'] ?? '~') ||
        (query['text'] ?? '').contains("'")) {
      throw ArgumentError('invalid tmux fixture');
    }
    if ((path == '/app/storage' || path == '/server/password') && !RegExp(r'^[a-zA-Z0-9]+$').hasMatch(password)) {
      throw ArgumentError('invalid test password');
    }
    final result = await {
      '/fingerprint': () async {
        await adb(['emu', 'finger', 'touch', query['finger'] ?? '1']);
        await Future<void>.delayed(const Duration(milliseconds: 180));
        return adb(['emu', 'finger', 'remove']);
      },
      '/vault-prompt': () async {
        final window = await adb(['shell', 'dumpsys', 'window']);
        if (!RegExp(r'mCurrentFocus=.*BiometricPrompt').hasMatch(window.stdout as String)) {
          return ProcessResult(0, 0, 'absent', '');
        }
        final ui = await adb(['exec-out', 'uiautomator', 'dump', '/dev/tty']);
        final xml = ui.stdout as String;
        if (!pinFieldVisible(xml) && !xml.toLowerCase().contains('text="use pin"')) {
          return ProcessResult(0, 0, 'absent', '');
        }
        final vault = xml.contains('text="Save the password"') ||
            xml.contains('text="Unlock remcode"') ||
            xml.contains('text="Forget the password"');
        final fallback = xml.contains('text="Unlock remcode with your PIN or pattern"');
        return ProcessResult(0, 0, vault ? 'vault' : (fallback ? 'fallback' : 'absent'), '');
      },
      '/pin': () async {
        final ui = await adb(['exec-out', 'uiautomator', 'dump', '/dev/tty']);
        final xml = ui.stdout as String;
        if (pinFieldVisible(xml)) return adb(['shell', 'input keyevent 8 8 8 8 66']);
        final nodes = RegExp(r'<node [^>]+>').allMatches(xml);
        for (final node in nodes) {
          final label = RegExp(r'text="([^"]+)"').firstMatch(node[0]!)?[1];
          if (label == null) continue;
          if (label.toLowerCase().contains('use pin')) {
            final bounds = RegExp(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"').firstMatch(node[0]!)!;
            final x = (int.parse(bounds[1]!) + int.parse(bounds[3]!)) ~/ 2;
            final y = (int.parse(bounds[2]!) + int.parse(bounds[4]!)) ~/ 2;
            await adb(['shell', 'input tap $x $y']);
            await Future<void>.delayed(const Duration(seconds: 1));
            return adb(['shell', 'input keyevent 8 8 8 8 66']);
          }
        }
        throw StateError('Android did not offer the PIN');
      },
      '/tmux/ls': () => asOwner("tmux list-sessions -F '#{session_name}' 2>/dev/null || true"),
      '/tmux/reset': () => asOwner('tmux kill-server 2>/dev/null || true'),
      '/tmux/new': () => asOwner("cd ${query['folder'] ?? '~'} && ln -sf /usr/bin/python3 ~/opencode && "
          "tmux new-session -d -s '$name' && "
          "tmux send-keys -t '=$name:' '${query['command'] == 'opencode' ? '~/opencode /usr/local/bin/opencode' : 'claude'}' Enter"),
      '/tmux/attach-laptop': () => asOwner(
          "setsid sh -c 'sleep 120 | TERM=xterm-256color script -qfc \"stty cols 200 rows 50; tmux attach -t =$name\" /dev/null' </dev/null >/dev/null 2>&1 &"),
      '/tmux/type-on-laptop': () => asOwner("tmux send-keys -t '=$name:' '${query['text'] ?? ''}'"),
      '/tmux/option': () => asOwner("tmux show-options -v -t '=$name:' ${query['option']}"),
      '/tmux/window-size': () => asOwner("tmux display -p -t '=$name:' '#{window_width}x#{window_height}'"),
      '/tmux/clients': () => asOwner("tmux display -p -t '=$name:' '#{session_attached}'"),
      '/tmux/folder': () => asOwner("tmux display -p -t '=$name:' '#{pane_current_path}'"),
      '/tmux/capture': () => asOwner("tmux -u capture-pane -p -S - -t '=$name:'"),
      '/tmux/hide': () => asRoot('mv /usr/bin/tmux /usr/bin/tmux.hidden'),
      '/tmux/restore': () => asRoot('mv /usr/bin/tmux.hidden /usr/bin/tmux'),
      '/server/pause': () => Process.run('docker', ['pause', container]),
      '/server/unpause': () => Process.run('docker', ['unpause', container]),
      '/server/cut-connections': () => asRoot("pkill -f '^[s]shd(-session)?: owner'"),
      '/server/new-host-key': () =>
          asRoot('rm -f /etc/ssh/ssh_host_* && ssh-keygen -A && kill -HUP 1'),
      '/server/password': () => asRoot("echo 'owner:$password' | chpasswd"),
      '/server/sshd-log': () => Process.run('docker', ['logs', container]),
      '/device/back': () => adb(['shell', 'input', 'keyevent', 'BACK']),
      '/device/rotate': () async {
        await adb(['shell', 'settings', 'put', 'system', 'accelerometer_rotation', '0']);
        return adb(['shell', 'settings', 'put', 'system', 'user_rotation', query['to'] == 'landscape' ? '1' : '0']);
      },
      '/device/network': () => adb(['shell', 'cmd', 'connectivity', 'airplane-mode', query['to'] == 'off' ? 'enable' : 'disable']),
      '/app/window': () => adb(['shell', 'dumpsys window windows | grep -A 12 "Window #.*$appId.MainActivity}"']),
      '/app/storage': () => adb(['shell', "run-as $appId sh -c 'find . -type f -exec grep -a -l $password {} +; echo scanned'"]),
      '/app/logcat': () => adb(['logcat', '-d']),
    }[path]!();
    final output = path == '/server/sshd-log' ? '${result.stdout}${result.stderr}' : result.stdout;
    return jsonEncode({'exitCode': result.exitCode, 'stdout': '$output', 'stderr': '${result.stderr}'});
  }
}

Future<void> main(List<String> args) async {
  final bench = Bench(args.isEmpty ? 'emulator-5580' : args.first);
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 8787);
  stdout.writeln('bench ready on ${server.port} for ${bench.device}');
  await for (final request in server) {
    try {
      request.response.write(await bench.answer(request.uri.path, request.uri.queryParameters));
    } on Object catch (error) {
      request.response
        ..statusCode = 500
        ..write(jsonEncode({'error': '$error'}));
    }
    await request.response.close();
  }
}
