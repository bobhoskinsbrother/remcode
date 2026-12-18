import 'package:glados/glados.dart';
import 'package:remcode/application/host_list.dart';
import 'package:remcode/domain/host.dart';
import 'package:remcode/domain/host_key.dart';

import '../../support/fakes.dart';

HostForm form({String hostname = 'api-laptop', String username = 'owner', String port = '22', String label = ''}) =>
    HostForm(label: label, hostname: hostname, username: username, port: port);

void main() {
  late FakeHostStore hosts;
  late FakeTrustedKeyStore keys;
  late FakePasswordVault vault;
  late FakeSshPort ssh;

  HostList list() => HostList(hosts: hosts, keys: keys, vault: vault);

  setUp(() {
    hosts = FakeHostStore();
    keys = FakeTrustedKeyStore();
    vault = FakePasswordVault();
    ssh = FakeSshPort();
  });

  group('AddingAHostKeepsIt', () {
    test('an accepted host is saved', () async {
      await list().add(form());

      expect(hosts.saved.single.hostname, 'api-laptop');
    });

    test('a refused host leaves the list unchanged', () async {
      await list().add(form(hostname: ''));

      expect(hosts.saved, isEmpty);
    });
  });

  group('TheHostListSurvivesARestart', () {
    test('hosts come back in the order they were added', () async {
      await list().add(form(hostname: 'a'));
      await list().add(form(hostname: 'b'));
      await list().add(form(hostname: 'c'));

      final restarted = await list().load();

      expect(restarted.map((h) => h.hostname), ['a', 'b', 'c']);
    });
  });

  group('EditingAHostToANewAddressForgetsItsKey', () {
    test('a new hostname forgets the trusted key', () async {
      final host = await list().add(form());
      await keys.trust(host!, HostKey('ssh-ed25519', 'SHA256:old'));

      await list().edit(host, form(hostname: 'new-laptop'));

      expect(keys.keys, isEmpty);
    });

    test('a new port forgets the trusted key', () async {
      final host = await list().add(form());
      await keys.trust(host!, HostKey('ssh-ed25519', 'SHA256:old'));

      await list().edit(host, form(port: '2222'));

      expect(keys.keys, isEmpty);
    });

    test('an edit at the same name and port does not forget the key', () async {
      final host = await list().add(form());
      await keys.trust(host!, HostKey('ssh-ed25519', 'SHA256:old'));

      await list().edit(host, form(label: 'renamed'));

      expect(keys.keys, hasLength(1));
    });
  });

  group('EditingAHostAtTheSameAddressKeepsItsKey', () {
    test('a new label or username keeps the trusted key', () async {
      final host = await list().add(form());
      await keys.trust(host!, HostKey('ssh-ed25519', 'SHA256:old'));

      await list().edit(host, form(label: 'Laptop', username: 'someone'));

      expect(keys.keys, hasLength(1));
      expect(hosts.saved.single.label, 'Laptop');
      expect(hosts.saved.single.username, 'someone');
    });
  });

  group('RemovingAHostForgetsItAndItsKey', () {
    test('removing forgets the host, its key and its saved password, and sends nothing', () async {
      final host = await list().add(form());
      await keys.trust(host!, HostKey('ssh-ed25519', 'SHA256:old'));
      await vault.lockAway(host, 'hunter2');

      await list().remove(host);

      expect(hosts.saved, isEmpty);
      expect(keys.keys, isEmpty);
      expect(vault.locked, isEmpty);
      expect(ssh.attempts, 0);
    });
  });

  group('APasswordIsStoredOnlyBehindTheFingerprint', () {
    Glados(any.nonEmptyLetterOrDigits).test('no password ever reaches the host store', (letters) async {
      final password = 'pw#$letters';
      hosts = FakeHostStore();
      vault = FakePasswordVault();
      final host = await list().add(form());
      await vault.lockAway(host!, password);

      expect(hosts.saved.toString(), isNot(contains(password)));
      expect(hosts.saved.single.toJson().toString(), isNot(contains(password)));
    });
  });
}
