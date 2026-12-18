import '../domain/host.dart';
import '../domain/host_key.dart';
import 'ports.dart';

class KeyTrust {
  KeyTrust({required this.store, required this.log, required this.question, required this.clock});

  final TrustedKeyStore store;
  final KeyChangeLog log;
  final KeyQuestion question;
  final Clock clock;

  Future<bool> check(Host host, HostKey presented) async {
    final trusted = await store.keyFor(host);
    if (trusted == null) {
      await store.trust(host, presented);
      return true;
    }
    if (trusted == presented) return true;
    return _replaceIfOwnerConfirms(host, trusted, presented);
  }

  Future<bool> _replaceIfOwnerConfirms(Host host, HostKey trusted, HostKey presented) async {
    final trustsNew = await question.warnHostChanged(host) && await question.confirmTrustingNewKey(host);
    if (!trustsNew) return false;
    await log.record(KeyChange(host: host, from: trusted, to: presented, at: clock.now()));
    await store.trust(host, presented);
    return true;
  }
}
