import 'dart:async';

import 'package:biometric_storage/biometric_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/connection.dart';
import '../domain/session_shelf.dart';
import 'platform/platform_ports.dart';
import 'ssh/dartssh_port.dart';
import 'storage/biometric_vault.dart';
import 'storage/preference_stores.dart';
import 'ui/remcode_app.dart';
import 'ui/services.dart';
import 'ui/theme.dart';

class StartupStep<T> {
  StartupStep(this.name, this.run, {this.limit = const Duration(seconds: 8)});

  final String name;
  final Future<T> Function() run;
  final Duration limit;

  Future<T> taken() => run().timeout(limit, onTimeout: () => throw TimeoutException('$name took longer than $limit'));
}

class Composition {
  Composition.forDevice({required this.namespace});

  final String namespace;

  Future<Widget> app() async => _Startup(composition: this);

  Future<Services> services() async {
    const settings = ConnectionSettings.standard();
    final preferences = Preferences(
      await StartupStep('preferences', SharedPreferences.getInstance).taken(),
      namespace,
    );
    final files = await StartupStep('biometric files', BiometricFileOpening(namespace, settings).open).taken();
    final enrolled = await StartupStep(
      'fingerprint enrolled',
      () async =>
          await BiometricStorage().canAuthenticate(options: StorageFileInitOptions(androidBiometricOnly: true)) ==
          CanAuthenticateResponse.success,
    ).taken().catchError((Object _) => false);
    final exits = ExitReading(preferences);
    final previousExit = await StartupStep('previous exit', exits.read).taken();
    final sessions = PreferenceSessionStore(preferences);
    return Services(
      hosts: PreferenceHostStore(preferences),
      sessions: sessions,
      keys: PreferenceTrustedKeyStore(preferences),
      keyLog: PreferenceKeyChangeLog(preferences),
      vault: BiometricVault(files: files, preferences: preferences),
      unlocker: BiometricUnlocker(
        files: files,
        enrolled: enrolled,
        recentUnlock: previousExit.closedByAndroidMidSession ? Duration.zero : null,
      ),
      previousExit: previousExit,
      exits: exits,
      clock: const SystemClock(),
      screen: const WakelockScreen(),
      clipboard: const SystemClipboard(),
      sizes: PreferenceTextSizeStore(preferences),
      ssh: DartsshPort(settings: settings),
      settings: settings,
      shelf: SessionShelf(await sessions.load()),
    );
  }
}

class _Startup extends StatefulWidget {
  const _Startup({required this.composition});

  final Composition composition;

  @override
  State<_Startup> createState() => _StartupState();
}

class _StartupState extends State<_Startup> {
  late final Future<Services> _services = widget.composition.services();

  @override
  Widget build(BuildContext context) => FutureBuilder<Services>(
        future: _services,
        builder: (context, snapshot) {
          final services = snapshot.data;
          if (services != null) return RemcodeApp(services: services);
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: RemcodeTheme.light(),
            home: Scaffold(
              body: Center(
                child: snapshot.hasError
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text('remcode could not start: ${snapshot.error}', textAlign: TextAlign.center),
                      )
                    : const CircularProgressIndicator(),
              ),
            ),
          );
        },
      );
}
