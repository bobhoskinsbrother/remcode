import 'package:glados/glados.dart';
import 'package:remcode/domain/app_opening.dart';
import 'package:remcode/domain/connection.dart';

AppOpeningStep step({
  bool passwordSaved = true,
  bool closedByAndroidMidSession = false,
  Duration? sinceUnlock,
  bool fingerprintEnrolled = true,
}) =>
    AppOpening(
      passwordSaved: passwordSaved,
      closedByAndroidMidSession: closedByAndroidMidSession,
      sinceUnlock: sinceUnlock,
      fingerprintEnrolled: fingerprintEnrolled,
      settings: ConnectionSettings.standard(),
    ).firstStep;

void main() {
  group('NothingSavedAsksForNoFingerprint', () {
    test('with nothing saved the app opens straight to its empty screen', () {
      expect(step(passwordSaved: false), isA<OpenEmpty>());
    });

    test('with nothing saved, even a phone without a fingerprint is asked for nothing', () {
      expect(step(passwordSaved: false, fingerprintEnrolled: false), isA<OpenEmpty>());
    });
  });

  group('OpeningTheAppAsksForTheFingerprint', () {
    test('an ordinary open with a saved password asks for the fingerprint', () {
      expect(step(), isA<AskForFingerprint>());
    });

    test('an open after the owner closed the app asks for the fingerprint, however recent the unlock', () {
      expect(step(closedByAndroidMidSession: false, sinceUnlock: const Duration(seconds: 5)), isA<AskForFingerprint>());
    });
  });

  group('ARecentUnlockStandsInForTheFingerprint', () {
    for (final (since, straightBack) in [
      (const Duration(minutes: 4, seconds: 59), true),
      (const Duration(minutes: 5), true),
      (const Duration(minutes: 5, seconds: 1), false),
    ]) {
      test('Android closed it mid-session and the phone was unlocked ${since.inSeconds}s ago: '
          '${straightBack ? 'straight back' : 'fingerprint'}', () {
        final first = step(closedByAndroidMidSession: true, sinceUnlock: since);

        expect(first, straightBack ? isA<GoStraightBack>() : isA<AskForFingerprint>());
      });
    }

    test('Android closed it but the phone reports no unlock time: fingerprint', () {
      expect(step(closedByAndroidMidSession: true, sinceUnlock: null), isA<AskForFingerprint>());
    });
  });

  group('WithNoFingerprintThePhonesPinIsEnough', () {
    test('a phone with no fingerprint enrolled asks for its PIN or pattern', () {
      expect(step(fingerprintEnrolled: false), isA<AskForPin>());
    });

    test('a recent unlock still stands in when no fingerprint is enrolled', () {
      expect(step(fingerprintEnrolled: false, closedByAndroidMidSession: true, sinceUnlock: const Duration(minutes: 1)),
          isA<GoStraightBack>());
    });
  });

  group('the whole decision table', () {
    Glados3(any.bool, any.bool, any.bool).test('exactly one step, and the fingerprint is only skipped when it should be',
        (saved, androidClosed, enrolled) {
      final first = step(
        passwordSaved: saved,
        closedByAndroidMidSession: androidClosed,
        sinceUnlock: const Duration(minutes: 1),
        fingerprintEnrolled: enrolled,
      );

      final expected = !saved
          ? OpenEmpty
          : androidClosed
              ? GoStraightBack
              : enrolled
                  ? AskForFingerprint
                  : AskForPin;
      expect(first.runtimeType, expected);
    });
  });
}
