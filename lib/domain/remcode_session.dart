import 'folder.dart';
import 'host.dart';
import 'session_name.dart';

class RemcodeSession {
  const RemcodeSession({
    required this.host,
    required this.name,
    required this.command,
    required this.folder,
    required this.added,
    required this.lastConnected,
  });

  RemcodeSession.fromJson(Map<String, Object?> json)
      : host = Host.fromJson(json['host'] as Map<String, Object?>),
        name = SessionName(json['name'] as String),
        command = json['command'] as String,
        folder = Folder(json['folder'] as String),
        added = DateTime.parse(json['added'] as String),
        lastConnected = json['lastConnected'] == null ? null : DateTime.parse(json['lastConnected'] as String);

  final Host host;
  final SessionName name;
  final String command;
  final Folder folder;
  final DateTime added;
  final DateTime? lastConnected;

  bool get hasNeverConnected => lastConnected == null;

  String get key => '${host.addressKey}/${name.text}';

  bool isSameSessionAs(RemcodeSession other) => other.key == key;

  RemcodeSession connectedAt(DateTime at) => RemcodeSession(
        host: host,
        name: name,
        command: command,
        folder: folder,
        added: added,
        lastConnected: at,
      );

  RemcodeSession edited({required SessionName name, required String command, required Folder folder}) =>
      RemcodeSession(host: host, name: name, command: command, folder: folder, added: added, lastConnected: lastConnected);

  Map<String, Object?> toJson() => {
        'host': host.toJson(),
        'name': name.text,
        'command': command,
        'folder': folder.text,
        'added': added.toIso8601String(),
        'lastConnected': lastConnected?.toIso8601String(),
      };

  @override
  String toString() => 'RemcodeSession($key)';
}
