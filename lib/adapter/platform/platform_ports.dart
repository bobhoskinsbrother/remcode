import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide ConnectionState;
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../application/ports.dart';
import '../../domain/connection.dart';
import '../../domain/connection_state.dart';
import '../../domain/host.dart';
import '../storage/preference_stores.dart';

class NetworkChanges {
  const NetworkChanges();

  Stream<bool> get online => const EventChannel('remcode/network').receiveBroadcastStream().cast<bool>().distinct();
}

class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now().toUtc();

  @override
  Future<void> wait(Duration duration) => Future.delayed(duration);
}

class WakelockScreen implements ScreenAwake {
  const WakelockScreen();

  @override
  void keepOn() => WakelockPlus.enable();

  @override
  void release() => WakelockPlus.disable();
}

class SystemClipboard implements PhoneClipboard {
  const SystemClipboard();

  @override
  Future<void> copy(String text) => Clipboard.setData(ClipboardData(text: text));

  @override
  Future<String> paste() async => (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
}

class AndroidPreviousExit implements PreviousExit {
  AndroidPreviousExit({required this.closedByAndroidMidSession});

  @override
  final bool closedByAndroidMidSession;
}

class ExitReading {
  ExitReading(this.preferences);

  static const _channel = MethodChannel('remcode/exit');

  final Preferences preferences;

  Future<AndroidPreviousExit> read() async {
    final wasInSession = preferences.flag('in_session');
    final reason = await _channel.invokeMethod<String>('lastExitReason').catchError((Object _) => 'unknown');
    return AndroidPreviousExit(closedByAndroidMidSession: wasInSession && reason == 'system');
  }

  Future<void> enteredSession() => preferences.putFlag('in_session', true);

  Future<void> leftSession() => preferences.putFlag('in_session', false);
}

class ScreenNotices extends ChangeNotifier implements ConnectionNotices {
  ConnectionState state = const Connected();
  String? message;

  void _show(ConnectionState next, String? text) {
    state = next;
    message = text;
    notifyListeners();
  }

  @override
  void cannotReach(Host host) => _show(const CannotReach(), "can't reach ${host.displayName}. Is Tailscale on?");

  @override
  void gaveUp(Host host, ConnectFailure failure) =>
      _show(const CannotReach(), "Gave up on ${host.displayName} after 30 seconds.");

  @override
  void reconnecting(Host host) => _show(const Reconnecting(), 'reconnecting to ${host.displayName}');

  @override
  void connected(Host host) => _show(const Connected(), null);

  @override
  void passwordRefused(Host host) => _show(const CannotReach(), '${host.displayName} refused the saved password.');

  @override
  void tell(String text) {
    message = text;
    notifyListeners();
  }

  void dismiss() {
    message = null;
    notifyListeners();
  }
}
