import 'package:glados/glados.dart';
import 'package:remcode/application/open_app.dart';
import 'package:remcode/domain/connection.dart';
import 'package:remcode/domain/folder.dart';
import 'package:remcode/domain/host.dart';
import 'package:remcode/domain/remcode_session.dart';
import 'package:remcode/domain/session_name.dart';

import '../../support/fakes.dart';

Host laptop() =>
    (HostForm(label: '', hostname: 'api-laptop', username: 'owner', port: '22').submit() as HostAccepted).host;

RemcodeSession session(String name, {DateTime? lastConnected, required DateTime added}) => RemcodeSession(
      host: laptop(),
      name: SessionName(name),
      command: 'claude',
      folder: Folder('~/Code/api'),
      added: added,
      lastConnected: lastConnected,
    );

class RecordingOpener implements SessionOpener {
  final List<(RemcodeSession, String)> opened = [];

  @override
  Future<void> open(RemcodeSession session, String password) async => opened.add((session, password));
}

void main() {
  late FakeUnlocker unlocker;
  late FakePasswordVault vault;
  late FakeSessionStore sessions;
  late FakePreviousExit previousExit;
  late RecordingOpener opener;
  late FakeClock clock;

  OpenApp openApp() => OpenApp(
        unlocker: unlocker,
        vault: vault,
        sessions: sessions,
        previousExit: previousExit,
        opener: opener,
        settings: ConnectionSettings.standard(),
      );

  setUp(() {
    clock = FakeClock();
    unlocker = FakeUnlocker();
    vault = FakePasswordVault();
    sessions = FakeSessionStore();
    previousExit = FakePreviousExit();
    opener = RecordingOpener();
  });

  Future<void> savedLaptop() async {
    await vault.lockAway(laptop(), 'hunter2');
    sessions.saved = [
      session('older', lastConnected: clock.now().subtract(const Duration(days: 2)), added: clock.now()),
      session('newest', lastConnected: clock.now().subtract(const Duration(hours: 1)), added: clock.now()),
    ];
  }

  group('AnEmptyAppPointsAtTheButton', () {
    test('with no sessions the app shows the empty screen and asks nothing', () async {
      final shown = await openApp().run();

      expect(shown, isA<ShowEmpty>());
      expect(unlocker.fingerprintAsks, 0);
      expect(unlocker.pinAsks, 0);
    });
  });

  group('OpeningTheAppAsksForTheFingerprint', () {
    test('the fingerprint is not asked for when nothing is saved', () async {
      await openApp().run();

      expect(unlocker.fingerprintAsks, 0);
    });

    test('the fingerprint is not asked for when Android closed the app within the unlock window', () async {
      await savedLaptop();
      previousExit.closedByAndroidMidSession = true;
      unlocker.sinceUnlock = const Duration(seconds: 10);

      await openApp().run();

      expect(unlocker.fingerprintAsks, 0);
    });
  });

  group('TheFingerprintReturnsToTheLastSession', () {
    test('with no sessions, an unlock opens nothing', () async {
      await vault.lockAway(laptop(), 'hunter2');

      await openApp().run();

      expect(opener.opened, isEmpty);
    });

    test('an accepted fingerprint releases the password and opens the most recently connected session', () async {
      await savedLaptop();

      await openApp().run();

      expect(unlocker.fingerprintAsks, 1);
      expect(opener.opened.single.$1.name.text, 'newest');
      expect(opener.opened.single.$2, 'hunter2');
    });
  });

  group('TheFingerprintConnectsToWhereTheOwnerLastWas', () {
    test('the session opened is on the host the owner was last on', () async {
      await savedLaptop();

      await openApp().run();

      expect(opener.opened.single.$1.host, laptop());
    });

    test('with no host last used, nothing is connected', () async {
      await openApp().run();

      expect(opener.opened, isEmpty);
    });

    test('with no saved password for the last host, nothing is connected and the password is asked for', () async {
      sessions.saved = [session('s', added: clock.now(), lastConnected: clock.now())];
      await vault.lockAway(
          (HostForm(label: '', hostname: 'other', username: 'owner', port: '22').submit() as HostAccepted).host, 'x');

      final shown = await openApp().run();

      expect(opener.opened, isEmpty);
      expect(shown, isA<AskForPassword>());
    });
  });

  group('TheFingerprintFallsBackToThePhonesPin', () {
    test('a refused fingerprint offers the PIN or pattern', () async {
      await savedLaptop();
      unlocker.fingerprintAnswer = false;

      await openApp().run();

      expect(unlocker.pinAsks, 1);
    });
  });

  group('ThePhonesPinReleasesThePasswordToo', () {
    test('an accepted PIN opens the last session just as the fingerprint does', () async {
      await savedLaptop();
      unlocker.fingerprintAnswer = false;

      await openApp().run();

      expect(opener.opened.single.$1.name.text, 'newest');
    });

    test('a refused PIN opens nothing and releases nothing', () async {
      await savedLaptop();
      unlocker
        ..fingerprintAnswer = false
        ..pinAnswer = false;

      final shown = await openApp().run();

      expect(shown, isA<StayLocked>());
      expect(opener.opened, isEmpty);
      expect(vault.released, isEmpty);
    });
  });

  group('WithNoFingerprintThePhonesPinIsEnough', () {
    test('a phone with no fingerprint asks for the PIN and never the fingerprint', () async {
      await savedLaptop();
      unlocker.fingerprintEnrolled = false;

      await openApp().run();

      expect(unlocker.fingerprintAsks, 0);
      expect(unlocker.pinAsks, 1);
      expect(opener.opened, hasLength(1));
    });
  });

  group('ARecentUnlockStandsInForTheFingerprint', () {
    test('back after Android closed the app, within five minutes of unlocking: straight in, nothing asked', () async {
      await savedLaptop();
      previousExit.closedByAndroidMidSession = true;
      unlocker.sinceUnlock = const Duration(minutes: 2);

      await openApp().run();

      expect(unlocker.fingerprintAsks, 0);
      expect(unlocker.pinAsks, 0);
      expect(opener.opened.single.$1.name.text, 'newest');
    });
  });

  group('APasswordIsKeptOnlyBehindTheFingerprint', () {
    Glados(any.nonEmptyLetterOrDigits).test('the password only ever comes out of the vault', (letters) async {
      final password = 'pw#$letters';
      await vault.lockAway(laptop(), password);
      sessions.saved = [session('s', added: clock.now(), lastConnected: clock.now())];
      opener.opened.clear();

      await openApp().run();

      expect(sessions.saved.toString(), isNot(contains(password)));
      expect(opener.opened.single.$2, password);
    });
  });
}
