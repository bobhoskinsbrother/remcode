import 'host.dart';

class HostKey {
  const HostKey(this.type, this.fingerprint);

  HostKey.fromJson(Map<String, Object?> json) : this(json['type'] as String, json['fingerprint'] as String);

  final String type;
  final String fingerprint;

  Map<String, Object?> toJson() => {'type': type, 'fingerprint': fingerprint};

  @override
  bool operator ==(Object other) => other is HostKey && other.type == type && other.fingerprint == fingerprint;

  @override
  int get hashCode => Object.hash(type, fingerprint);

  @override
  String toString() => '$type $fingerprint';
}

class KeyChange {
  const KeyChange({required this.host, required this.from, required this.to, required this.at});

  final Host host;
  final HostKey from;
  final HostKey to;
  final DateTime at;
}
