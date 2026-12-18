import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/add_session.dart';
import '../../application/open_app.dart';
import '../../application/session_switcher.dart';
import '../../domain/remcode_session.dart';
import '../platform/platform_ports.dart';
import 'add_session_flow.dart';
import 'dialogs.dart';
import 'empty_screen.dart';
import 'live_session.dart';
import 'services.dart';
import 'session_list_sheet.dart';
import 'terminal_screen.dart';
import 'theme.dart';

class RemcodeApp extends StatelessWidget {
  const RemcodeApp({super.key, required this.services});

  final Services services;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'remcode',
        debugShowCheckedModeBanner: false,
        theme: RemcodeTheme.light(),
        builder: (_, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.dark.copyWith(
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarIconBrightness: Brightness.dark,
          ),
          child: child!,
        ),
        navigatorKey: services.navigator,
        scaffoldMessengerKey: services.messenger,
        home: _Root(services: services),
      );
}

enum _Phase { starting, unlocking, locked, empty, live }

class _Root extends StatefulWidget {
  const _Root({required this.services});

  final Services services;

  @override
  State<_Root> createState() => _RootState();
}

class _RootSwitches implements SwitchActions {
  _RootSwitches(this.root);

  final _RootState root;

  @override
  Future<void> detach(RemcodeSession session) => root._detachLive();

  @override
  Future<void> open(RemcodeSession session) => root._openSaved(session);
}

class _RootState extends State<_Root> implements SessionOpener {
  _Phase _phase = _Phase.starting;
  LiveSession? _live;
  late final AppLifecycleListener _lifecycle;
  late final StreamSubscription<bool> _network;

  Services get services => widget.services;

  late final AddSession _adding = services.adding((session) {
    services.navigator.currentState?.popUntil((route) => route.isFirst);
    return _openSaved(session);
  });

  @override
  void initState() {
    super.initState();
    services.connector.appInFront = true;
    _network = const NetworkChanges().online.listen(services.networkChanged);
    services.notices.addListener(_noticed);
    _lifecycle = AppLifecycleListener(
      onResume: () {
        services.connector.appInFront = true;
        services.connector.appResumed();
      },
      onHide: () => services.connector.appInFront = false,
    );
    _openApp();
  }

  Future<void> _openApp() async {
    setState(() => _phase = services.vault.holdsAnyPassword ? _Phase.unlocking : _Phase.starting);
    final screen = await OpenApp(
      unlocker: services.unlocker,
      vault: services.vault,
      sessions: services.sessions,
      previousExit: services.previousExit,
      opener: this,
      settings: services.settings,
    ).run();
    if (!mounted) return;
    final next = <(bool, _Phase)>[
      (screen is ShowEmpty, _Phase.empty),
      (screen is StayLocked, _Phase.locked),
      (screen is AskForPassword, _Phase.empty),
      (true, _Phase.live),
    ].firstWhere((r) => r.$1).$2;
    setState(() => _phase = next);
    if (screen is AskForPassword) _askForNewPassword(screen.host.displayName, () => services.shelf.mostRecentlyConnected);
  }

  void _noticed() {
    final message = services.notices.message;
    if (message == null) return;
    services.messenger.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
    services.notices.dismiss();
  }

  @override
  Future<void> open(RemcodeSession session, String password) async {
    final live = LiveSession(services: services, session: session);
    live.addListener(() => _liveChanged(live));
    setState(() {
      _live = live;
      _phase = _Phase.live;
    });
    await live.start(password);
  }

  void _liveChanged(LiveSession live) {
    if (!mounted || live != _live) return;
    if (live.phase == LivePhase.folderMissing) {
      live.detach();
      _live = null;
      setState(() => _phase = _Phase.empty);
      services.navigator.currentState?.push(MaterialPageRoute<void>(
        builder: (_) => SessionFormPage(services: services, adding: _adding, host: live.session.host, editing: live.session),
      ));
    }
    if (live.phase == LivePhase.passwordNeeded) {
      _live = null;
      setState(() => _phase = _Phase.empty);
      _askForNewPassword(live.session.host.displayName, () => live.session);
    }
    if (live.phase == LivePhase.noTmux || live.phase == LivePhase.ended) {
      live.detach();
      _live = null;
      setState(() => _phase = _Phase.empty);
    }
  }

  void _askForNewPassword(String hostName, RemcodeSession? Function() session) {
    final target = session();
    if (target == null) return;
    services.navigator.currentState?.push(MaterialPageRoute<void>(
      builder: (page) => PasswordPage(
        title: '$hostName refused the saved password',
        onPassword: (password) async {
          Navigator.of(page).pop();
          await _adding.replacePassword(target.host, password);
          await open(target, password);
        },
      ),
    ));
  }

  Future<void> _openSaved(RemcodeSession session) async {
    final current = _live;
    if (current != null) await current.detach();
    final password = await services.vault.release(session.host);
    if (password == null) {
      _askForNewPassword(session.host.displayName, () => session);
      return;
    }
    await open(session, password);
  }

  Future<void> _detachLive() async {
    final live = _live;
    _live = null;
    await live?.detach();
    if (mounted) setState(() => _phase = _Phase.empty);
  }

  void _showList() {
    final switcher = SessionSwitcher(shelf: services.shelf, actions: _RootSwitches(this));
    final context = services.navigator.currentContext;
    if (context == null) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => SessionListSheet(
        list: switcher.list(now: services.clock.now()),
        onChoose: (id) async {
          final route = ModalRoute.of(sheet);
          Navigator.of(sheet).pop();
          await route?.completed;
          if (!mounted) return;
          final chosen = _byId(id);
          final current = _live?.session;
          if (chosen == null) return;
          current == null ? _openSaved(chosen) : switcher.choose(current: current, chosen: chosen);
        },
        onAdd: () {
          Navigator.of(sheet).pop();
          services.navigator.currentState?.push(MaterialPageRoute<void>(
            builder: (_) => HostPickerPage(services: services, adding: _adding),
          ));
        },
        onEdit: (id) {
          final session = _byId(id);
          if (session == null) return;
          services.navigator.currentState?.push(MaterialPageRoute<void>(
            builder: (_) => SessionFormPage(services: services, adding: _adding, host: session.host, editing: session),
          ));
        },
        onDelete: _delete,
        onEnd: (id) async {
          final session = _byId(id);
          if (session == null) return;
          final route = ModalRoute.of(sheet);
          Navigator.of(sheet).pop();
          await route?.completed;
          if (mounted) await _end(session);
        },
      ),
    );
  }

  Future<void> _end(RemcodeSession session) async {
    final live = _live;
    if (!await services.actions.end(session)) return;
    if (live != null && live == _live && live.session.isSameSessionAs(session)) await _detachLive();
  }

  Future<void> _delete(String id) async {
    final session = _byId(id);
    if (session == null) return;
    final endItToo = await DialogDeleteChoice(services.navigator).ask(session.name.text);
    if (endItToo == null) return;
    if (_live?.session.isSameSessionAs(session) ?? false) await _detachLive();
    await services.actions.delete(session, endItToo: endItToo);
    if (!services.shelf.ordered.any(session.isSameSessionAs)) {
      services.navigator.currentState?.popUntil((route) => route.isFirst);
    }
    if (mounted) setState(() {});
  }

  RemcodeSession? _byId(String id) => services.shelf.ordered.where((s) => s.key == id).firstOrNull;

  @override
  void dispose() {
    _network.cancel();
    _live?.detach();
    _lifecycle.dispose();
    services.notices.removeListener(_noticed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final live = _live;
    if (_phase == _Phase.live && live != null) {
      return TerminalScreen(key: ObjectKey(live), services: services, live: live, onShowList: _showList, onDetach: _detachLive);
    }
    return <(bool, Widget Function())>[
      (_phase == _Phase.unlocking, () => const _Locked(key: ValueKey('fingerprint-prompt'), onUnlock: null)),
      (_phase == _Phase.locked, () => _Locked(onUnlock: _openApp)),
      (_phase == _Phase.starting, () => const Scaffold(body: Center(child: CircularProgressIndicator()))),
      (true, _home),
    ].firstWhere((r) => r.$1).$2();
  }

  Widget _home() {
    final last = services.shelf.ordered.firstOrNull;
    if (last == null) return EmptyScreen(onAdd: _addFirst);
    return EmptyScreen(
      onAdd: _showList,
      lastSession: '${last.name} · ${last.host.displayName}',
      onResume: () => _openSaved(last),
    );
  }

  void _addFirst() => services.navigator.currentState?.push(MaterialPageRoute<void>(
        builder: (_) => HostPickerPage(services: services, adding: _adding),
      ));
}

class _Locked extends StatelessWidget {
  const _Locked({super.key, required this.onUnlock});

  final VoidCallback? onUnlock;

  @override
  Widget build(BuildContext context) {
    const palette = Palette();
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.fingerprint, size: 72, color: palette.accent),
            const SizedBox(height: 16),
            Text(onUnlock == null ? 'Unlocking…' : 'remcode is locked', style: TextStyle(color: palette.text)),
            if (onUnlock != null) ...[
              const SizedBox(height: 16),
              FilledButton(key: const ValueKey('unlock'), onPressed: onUnlock, child: const Text('Unlock')),
            ],
          ],
        ),
      ),
    );
  }
}
