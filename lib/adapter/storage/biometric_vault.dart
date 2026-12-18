import 'dart:convert';

import 'package:biometric_storage/biometric_storage.dart';

import '../../application/ports.dart';
import '../../domain/connection.dart';
import '../../domain/host.dart';
import 'preference_stores.dart';

class BiometricFiles {
  BiometricFiles({required this.fingerprint, required this.pin, required this.vault});

  final BiometricStorageFile fingerprint;
  final BiometricStorageFile pin;
  final BiometricStorageFile vault;
}

class BiometricFileOpening {
  BiometricFileOpening(this.namespace, this.settings);

  final String namespace;
  final ConnectionSettings settings;

  Future<BiometricFiles> open() async {
    final storage = BiometricStorage();
    final fingerprint = await storage.getStorage(
      '$namespace-fingerprint',
      options: StorageFileInitOptions(androidBiometricOnly: true),
    );
    final pin = await storage.getStorage(
      '$namespace-pin',
      options: StorageFileInitOptions(
        androidBiometricOnly: false,
        androidAuthenticationValidityDuration: const Duration(seconds: 1),
      ),
    );
    final vault = await storage.getStorage(
      '$namespace-vault',
      options: StorageFileInitOptions(
        androidBiometricOnly: false,
        androidAuthenticationValidityDuration: settings.unlockStandsInFor,
      ),
    );
    return BiometricFiles(fingerprint: fingerprint, pin: pin, vault: vault);
  }
}

class Prompt {
  const Prompt(this.title);

  final String title;

  PromptInfo get info => PromptInfo(
        androidPromptInfo: AndroidPromptInfo(title: title, negativeButton: 'Cancel', confirmationRequired: false),
      );
}

class BiometricUnlocker implements Unlocker {
  BiometricUnlocker({required this.files, required this.enrolled, required this.recentUnlock});

  final BiometricFiles files;
  final bool enrolled;
  final Duration? recentUnlock;

  @override
  bool get fingerprintEnrolled => enrolled;

  @override
  Duration? get sinceUnlock => recentUnlock;

  @override
  Future<bool> askForFingerprint() => _ask(files.fingerprint, const Prompt('Unlock remcode'));

  @override
  Future<bool> askForPin() => _ask(files.pin, const Prompt('Unlock remcode with your PIN or pattern'));

  Future<bool> _ask(BiometricStorageFile file, Prompt prompt) async {
    try {
      await file.write('present', promptInfo: prompt.info);
      return true;
    } on AuthException {
      return false;
    }
  }
}

class BiometricVault implements PasswordVault {
  BiometricVault({required this.files, required this.preferences});

  final BiometricFiles files;
  final Preferences preferences;

  List<String> get _held => preferences.list('vault_index').cast<String>();

  @override
  bool get holdsAnyPassword => _held.isNotEmpty;

  @override
  Future<bool> holdsPasswordFor(Host host) async => _held.contains(host.addressKey);

  @override
  Future<void> lockAway(Host host, String password) async {
    final all = await _readAll() ?? {};
    await files.vault.write(jsonEncode({...all, host.addressKey: password}), promptInfo: const Prompt('Save the password').info);
    await preferences.put('vault_index', {..._held, host.addressKey}.toList());
  }

  @override
  Future<String?> release(Host host) async => (await _readAll())?[host.addressKey] as String?;

  @override
  Future<void> forget(Host host) async {
    final all = await _readAll();
    if (all != null) {
      await files.vault.write(jsonEncode({...all}..remove(host.addressKey)), promptInfo: const Prompt('Forget the password').info);
    }
    await preferences.put('vault_index', _held.where((k) => k != host.addressKey).toList());
  }

  Future<Map<String, Object?>?> _readAll() async {
    try {
      final text = await files.vault.read(promptInfo: const Prompt('Unlock remcode').info);
      return text == null || text.isEmpty ? <String, Object?>{} : jsonDecode(text) as Map<String, Object?>;
    } on AuthException {
      return null;
    }
  }
}
