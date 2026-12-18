import '../domain/app_opening.dart';
import '../domain/connection.dart';
import '../domain/host.dart';
import '../domain/remcode_session.dart';
import '../domain/session_shelf.dart';
import 'ports.dart';

sealed class AppScreen {}

class ShowEmpty extends AppScreen {}

class StayLocked extends AppScreen {}

class AskForPassword extends AppScreen {
  AskForPassword(this.host);

  final Host host;
}

class ShowSession extends AppScreen {
  ShowSession(this.session);

  final RemcodeSession session;
}

abstract interface class SessionOpener {
  Future<void> open(RemcodeSession session, String password);
}

class OpenApp {
  OpenApp({
    required this.unlocker,
    required this.vault,
    required this.sessions,
    required this.previousExit,
    required this.opener,
    required this.settings,
  });

  final Unlocker unlocker;
  final PasswordVault vault;
  final SessionStore sessions;
  final PreviousExit previousExit;
  final SessionOpener opener;
  final ConnectionSettings settings;

  Future<AppScreen> run() async {
    final shelf = SessionShelf(await sessions.load());
    final last = shelf.mostRecentlyConnected ?? shelf.ordered.firstOrNull;
    final step = AppOpening(
      passwordSaved: vault.holdsAnyPassword && last != null,
      closedByAndroidMidSession: previousExit.closedByAndroidMidSession,
      sinceUnlock: unlocker.sinceUnlock,
      fingerprintEnrolled: unlocker.fingerprintEnrolled,
      settings: settings,
    ).firstStep;
    if (!step.opensASession || last == null) return ShowEmpty();
    if (!await _unlock(step)) return StayLocked();
    final password = await vault.release(last.host);
    if (password == null) return AskForPassword(last.host);
    await opener.open(last, password);
    return ShowSession(last);
  }

  Future<bool> _unlock(AppOpeningStep step) async =>
      step.needsNothing ||
      (step.triesFingerprint && await unlocker.askForFingerprint()) ||
      (step.triesPin && await unlocker.askForPin());
}
