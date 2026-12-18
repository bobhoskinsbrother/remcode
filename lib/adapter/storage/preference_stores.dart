import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../application/ports.dart';
import '../../domain/host.dart';
import '../../domain/host_key.dart';
import '../../domain/remcode_session.dart';
import '../../domain/text_size.dart';

class Preferences {
  Preferences(this.prefs, this.namespace);

  final SharedPreferences prefs;
  final String namespace;

  String _key(String name) => '$namespace.$name';

  List<Object?> list(String name) => jsonDecode(prefs.getString(_key(name)) ?? '[]') as List<Object?>;

  Map<String, Object?> map(String name) => jsonDecode(prefs.getString(_key(name)) ?? '{}') as Map<String, Object?>;

  Future<void> put(String name, Object value) => prefs.setString(_key(name), jsonEncode(value));

  double? number(String name) => prefs.getDouble(_key(name));

  Future<void> putNumber(String name, double value) => prefs.setDouble(_key(name), value);

  bool flag(String name) => prefs.getBool(_key(name)) ?? false;

  Future<void> putFlag(String name, bool value) => prefs.setBool(_key(name), value);
}

class PreferenceHostStore implements HostStore {
  PreferenceHostStore(this.preferences);

  final Preferences preferences;

  @override
  Future<List<Host>> load() async =>
      preferences.list('hosts').map((json) => Host.fromJson(json! as Map<String, Object?>)).toList();

  @override
  Future<void> save(List<Host> hosts) => preferences.put('hosts', hosts.map((h) => h.toJson()).toList());
}

class PreferenceSessionStore implements SessionStore {
  PreferenceSessionStore(this.preferences);

  final Preferences preferences;

  @override
  Future<List<RemcodeSession>> load() async =>
      preferences.list('sessions').map((json) => RemcodeSession.fromJson(json! as Map<String, Object?>)).toList();

  @override
  Future<void> save(List<RemcodeSession> sessions) =>
      preferences.put('sessions', sessions.map((s) => s.toJson()).toList());
}

class PreferenceTrustedKeyStore implements TrustedKeyStore {
  PreferenceTrustedKeyStore(this.preferences);

  final Preferences preferences;

  @override
  Future<HostKey?> keyFor(Host host) async {
    final json = preferences.map('trusted_keys')[host.addressKey];
    return json == null ? null : HostKey.fromJson(json as Map<String, Object?>);
  }

  @override
  Future<void> trust(Host host, HostKey key) =>
      preferences.put('trusted_keys', {...preferences.map('trusted_keys'), host.addressKey: key.toJson()});

  @override
  Future<void> forget(Host host) =>
      preferences.put('trusted_keys', {...preferences.map('trusted_keys')}..remove(host.addressKey));
}

class PreferenceKeyChangeLog implements KeyChangeLog {
  PreferenceKeyChangeLog(this.preferences);

  final Preferences preferences;

  @override
  Future<void> record(KeyChange change) => preferences.put('key_changes', [
        ...preferences.list('key_changes'),
        {
          'host': change.host.addressKey,
          'from': change.from.toJson(),
          'to': change.to.toJson(),
          'at': change.at.toIso8601String(),
        },
      ]);
}

class PreferenceTextSizeStore implements TextSizeStore {
  PreferenceTextSizeStore(this.preferences);

  final Preferences preferences;

  @override
  Future<TextSize?> load() async {
    final points = preferences.number('text_size');
    return points == null ? null : TextSize(points);
  }

  @override
  Future<void> save(TextSize size) => preferences.putNumber('text_size', size.points);
}
