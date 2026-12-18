class Port {
  const Port(this.number);

  const Port.standard() : number = 22;

  static const lowest = 1;
  static const highest = 65535;

  final int number;

  @override
  bool operator ==(Object other) => other is Port && other.number == number;

  @override
  int get hashCode => number.hashCode;

  @override
  String toString() => '$number';
}

class PortText {
  PortText(String text) : text = text.trim();

  final String text;

  Port? get asPort {
    final number = text.isEmpty ? const Port.standard().number : int.tryParse(text);
    return number != null && number >= Port.lowest && number <= Port.highest ? Port(number) : null;
  }
}

enum HostProblem { missingHostname, missingUsername, portOutOfRange }

class Host {
  const Host({required this.label, required this.hostname, required this.username, required this.port});

  Host.fromJson(Map<String, Object?> json)
      : label = json['label'] as String? ?? '',
        hostname = json['hostname'] as String,
        username = json['username'] as String,
        port = Port(json['port'] as int? ?? const Port.standard().number);

  final String label;
  final String hostname;
  final String username;
  final Port port;

  String get displayName => label.isEmpty ? hostname : label;

  String get address => '$username@$hostname';

  String get addressKey => '$hostname:${port.number}';

  bool isAtSameAddressAs(Host other) => other.addressKey == addressKey;

  Map<String, Object?> toJson() => {'label': label, 'hostname': hostname, 'username': username, 'port': port.number};

  @override
  bool operator ==(Object other) =>
      other is Host &&
      other.label == label &&
      other.hostname == hostname &&
      other.username == username &&
      other.port == port;

  @override
  int get hashCode => Object.hash(label, hostname, username, port);

  @override
  String toString() => 'Host($address:${port.number})';
}

sealed class HostFormOutcome {}

class HostAccepted extends HostFormOutcome {
  HostAccepted(this.host);

  final Host host;
}

class HostRefused extends HostFormOutcome {
  HostRefused(this.problems);

  final Set<HostProblem> problems;
}

class HostForm {
  HostForm({required this.label, required this.hostname, required this.username, required this.port});

  HostForm.blank() : this(label: '', hostname: '', username: '', port: '${const Port.standard().number}');

  HostForm.editing(Host host)
      : this(label: host.label, hostname: host.hostname, username: host.username, port: '${host.port.number}');

  final String label;
  final String hostname;
  final String username;
  final String port;

  HostFormOutcome submit() {
    final name = hostname.trim();
    final user = username.trim();
    final chosenPort = PortText(port).asPort;
    final problems = {
      if (name.isEmpty) HostProblem.missingHostname,
      if (user.isEmpty) HostProblem.missingUsername,
      if (chosenPort == null) HostProblem.portOutOfRange,
    };
    return problems.isEmpty
        ? HostAccepted(Host(label: label.trim(), hostname: name, username: user, port: chosenPort!))
        : HostRefused(problems);
  }
}
