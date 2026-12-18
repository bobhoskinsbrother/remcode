import 'package:glados/glados.dart';
import 'package:remcode/domain/host.dart';

HostForm form({
  String label = '',
  String hostname = 'api-laptop',
  String username = 'owner',
  String port = '22',
}) =>
    HostForm(label: label, hostname: hostname, username: username, port: port);

Host accepted(HostForm form) => (form.submit() as HostAccepted).host;

Set<HostProblem> refused(HostForm form) => (form.submit() as HostRefused).problems;

void main() {
  group('config defaults', () {
    test('the default port is 22', () {
      expect(Port.standard().number, 22);
    });

    test('the lowest port is 1 and the highest 65535', () {
      expect(Port.lowest, 1);
      expect(Port.highest, 65535);
    });
  });

  group('AddingAHostKeepsIt', () {
    test('a host with a name, a user and a port in range is accepted with every field', () {
      final host = accepted(form(label: 'Laptop', port: '2222'));

      expect(host.label, 'Laptop');
      expect(host.hostname, 'api-laptop');
      expect(host.username, 'owner');
      expect(host.port.number, 2222);
    });

    test('its address is user at hostname', () {
      expect(accepted(form()).address, 'owner@api-laptop');
    });

    test('its display name is the label, or the hostname when the label is empty', () {
      expect(accepted(form(label: 'Laptop')).displayName, 'Laptop');
      expect(accepted(form()).displayName, 'api-laptop');
    });
  });

  group('ABlankPortIsTheDefault', () {
    test('a new form starts with the port filled in as 22', () {
      expect(HostForm.blank().port, '22');
    });

    test('a port left blank is 22', () {
      expect(accepted(form(port: '')).port.number, 22);
      expect(accepted(form(port: '   ')).port.number, 22);
    });

    test('a port that was typed is not replaced by the default', () {
      expect(accepted(form(port: '2222')).port.number, 2222);
    });
  });

  group('AHostWithoutANameOrUserIsRefused', () {
    test('an empty hostname is refused', () {
      expect(refused(form(hostname: '')), {HostProblem.missingHostname});
    });

    test('an empty username is refused', () {
      expect(refused(form(username: '')), {HostProblem.missingUsername});
    });

    test('a hostname or username of only spaces is refused as empty', () {
      expect(refused(form(hostname: '  ', username: ' ')),
          {HostProblem.missingHostname, HostProblem.missingUsername});
    });
  });

  group('APortOutsideTheRangeIsRefused', () {
    for (final ok in ['1', '22', '65535']) {
      test('port $ok is in range and not refused', () {
        expect(accepted(form(port: ok)).port.number, int.parse(ok));
      });
    }

    for (final bad in ['0', '65536', '-1', 'ssh', '22.5']) {
      test('port "$bad" is refused', () {
        expect(refused(form(port: bad)), {HostProblem.portOutOfRange});
      });
    }
  });

  group('NamesAreTrimmed', () {
    test('spaces around the label, hostname and username are dropped', () {
      final host = accepted(form(label: ' Laptop ', hostname: ' api-laptop ', username: ' owner '));

      expect(host.label, 'Laptop');
      expect(host.hostname, 'api-laptop');
      expect(host.username, 'owner');
    });
  });

  group('AHostHasANameAUserAndAPort', () {
    Glados3(any.letterOrDigits, any.letterOrDigits, any.int).test(
        'whatever the form holds, an accepted host always has a hostname, a username and a port in range',
        (hostname, username, port) {
      final outcome = form(hostname: hostname, username: username, port: '$port').submit();
      if (outcome is HostAccepted) {
        expect(outcome.host.hostname, isNotEmpty);
        expect(outcome.host.username, isNotEmpty);
        expect(outcome.host.port.number, inInclusiveRange(1, 65535));
      }
    });
  });

  group('editing', () {
    test('a form for an existing host starts with its values', () {
      final host = accepted(form(label: 'Laptop', port: '2222'));
      final editing = HostForm.editing(host);

      expect(editing.label, 'Laptop');
      expect(editing.hostname, 'api-laptop');
      expect(editing.username, 'owner');
      expect(editing.port, '2222');
    });

    test('a host at the same name and port is at the same address', () {
      final before = accepted(form());
      final after = accepted(form(label: 'renamed', username: 'other'));

      expect(after.isAtSameAddressAs(before), isTrue);
    });

    test('a different name or port is a different address', () {
      final before = accepted(form());

      expect(accepted(form(hostname: 'other')).isAtSameAddressAs(before), isFalse);
      expect(accepted(form(port: '2222')).isAtSameAddressAs(before), isFalse);
    });
  });
}
