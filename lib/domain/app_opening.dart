import 'connection.dart';

sealed class AppOpeningStep {
  bool get opensASession => true;

  bool get needsNothing => false;

  bool get triesFingerprint => false;

  bool get triesPin => false;
}

class OpenEmpty extends AppOpeningStep {
  @override
  bool get opensASession => false;
}

class AskForFingerprint extends AppOpeningStep {
  @override
  bool get triesFingerprint => true;

  @override
  bool get triesPin => true;
}

class AskForPin extends AppOpeningStep {
  @override
  bool get triesPin => true;
}

class GoStraightBack extends AppOpeningStep {
  @override
  bool get needsNothing => true;
}

class AppOpening {
  AppOpening({
    required this.passwordSaved,
    required this.closedByAndroidMidSession,
    required this.sinceUnlock,
    required this.fingerprintEnrolled,
    required this.settings,
  });

  final bool passwordSaved;
  final bool closedByAndroidMidSession;
  final Duration? sinceUnlock;
  final bool fingerprintEnrolled;
  final ConnectionSettings settings;

  bool get _unlockStandsIn {
    final since = sinceUnlock;
    return closedByAndroidMidSession && since != null && since <= settings.unlockStandsInFor;
  }

  AppOpeningStep get firstStep => <(bool, AppOpeningStep Function())>[
        (!passwordSaved, OpenEmpty.new),
        (_unlockStandsIn, GoStraightBack.new),
        (fingerprintEnrolled, AskForFingerprint.new),
        (true, AskForPin.new),
      ].firstWhere((rule) => rule.$1).$2();
}
