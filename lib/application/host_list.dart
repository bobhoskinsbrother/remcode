import '../domain/host.dart';
import 'ports.dart';

class HostList {
  HostList({required this.hosts, required this.keys, required this.vault});

  final HostStore hosts;
  final TrustedKeyStore keys;
  final PasswordVault vault;

  Future<List<Host>> load() => hosts.load();

  Future<Host?> add(HostForm form) async {
    final outcome = form.submit();
    if (outcome is! HostAccepted) return null;
    await hosts.save([...await hosts.load(), outcome.host]);
    return outcome.host;
  }

  Future<Host?> edit(Host host, HostForm form) async {
    final outcome = form.submit();
    if (outcome is! HostAccepted) return null;
    if (!outcome.host.isAtSameAddressAs(host)) await keys.forget(host);
    final all = await hosts.load();
    await hosts.save([for (final h in all) h.isAtSameAddressAs(host) ? outcome.host : h]);
    return outcome.host;
  }

  Future<void> remove(Host host) async {
    final all = await hosts.load();
    await hosts.save(all.where((h) => !h.isAtSameAddressAs(host)).toList());
    await keys.forget(host);
    await vault.forget(host);
  }
}
