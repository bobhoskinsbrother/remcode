import 'package:glados/glados.dart';
import 'package:remcode/application/key_trust.dart';
import 'package:remcode/domain/host.dart';
import 'package:remcode/domain/host_key.dart';

import '../../support/fakes.dart';

Host laptop() =>
    (HostForm(label: '', hostname: 'api-laptop', username: 'owner', port: '22').submit() as HostAccepted).host;

final first = HostKey('ssh-ed25519', 'SHA256:first');
final second = HostKey('ssh-ed25519', 'SHA256:second');

void main() {
  late FakeTrustedKeyStore store;
  late FakeKeyChangeLog log;
  late FakeKeyQuestion question;
  late FakeClock clock;

  KeyTrust trust() => KeyTrust(store: store, log: log, question: question, clock: clock);

  setUp(() {
    store = FakeTrustedKeyStore();
    log = FakeKeyChangeLog();
    question = FakeKeyQuestion();
    clock = FakeClock();
  });

  group('AFirstKeyIsTrustedSilently', () {
    test('the first key a host shows is accepted and kept without asking', () async {
      expect(await trust().check(laptop(), first), isTrue);

      expect(await store.keyFor(laptop()), first);
      expect(question.warnedAbout, isEmpty);
      expect(question.askedToConfirm, isEmpty);
    });
  });

  group('AKnownKeyIsAcceptedSilently', () {
    test('the trusted key is accepted without asking', () async {
      await store.trust(laptop(), first);

      expect(await trust().check(laptop(), first), isTrue);
      expect(question.warnedAbout, isEmpty);
    });

    test('a key of the same fingerprint but another type is not the trusted key', () async {
      await store.trust(laptop(), first);

      expect(await trust().check(laptop(), HostKey('ecdsa-sha2-nistp256', 'SHA256:first')), isFalse);
      expect(question.warnedAbout, [laptop()]);
    });
  });

  group('AChangedKeyStopsAndWarns', () {
    test('a different key warns that this is not the same host', () async {
      await store.trust(laptop(), first);

      await trust().check(laptop(), second);

      expect(question.warnedAbout, [laptop()]);
    });
  });

  group('RejectingAKeyEndsTheConnection', () {
    test('cancelling the warning refuses the key and keeps the old one', () async {
      await store.trust(laptop(), first);
      question.trustsNewKey = false;

      expect(await trust().check(laptop(), second), isFalse);
      expect(await store.keyFor(laptop()), first);
      expect(log.entries, isEmpty);
    });
  });

  group('TrustingTheNewKeyAsksToConfirm', () {
    test('choosing to trust the new key asks to confirm before anything changes', () async {
      await store.trust(laptop(), first);
      question
        ..trustsNewKey = true
        ..confirms = false;

      expect(await trust().check(laptop(), second), isFalse);
      expect(question.askedToConfirm, [laptop()]);
      expect(await store.keyFor(laptop()), first);
    });
  });

  group('ConfirmingTheNewKeyReplacesTheOldAndLogsIt', () {
    test('confirming replaces the key, logs the change with its time, and accepts', () async {
      await store.trust(laptop(), first);
      question
        ..trustsNewKey = true
        ..confirms = true;

      expect(await trust().check(laptop(), second), isTrue);
      expect(await store.keyFor(laptop()), second);
      expect(log.entries.single.host, laptop());
      expect(log.entries.single.from, first);
      expect(log.entries.single.to, second);
      expect(log.entries.single.at, clock.now());
    });
  });

  group('OneTrustedKeyPerHost', () {
    Glados(any.list(any.bool)).test('after any run of changes and choices a host has exactly one trusted key',
        (choices) async {
      store = FakeTrustedKeyStore();
      var n = 0;
      for (final choice in choices) {
        question
          ..trustsNewKey = choice
          ..confirms = choice;
        await trust().check(laptop(), HostKey('ssh-ed25519', 'SHA256:${n++}'));
        expect(store.keys.length, 1);
      }
    });
  });
}
