import 'package:material_ui/material_ui.dart';

import '../../application/add_session.dart';
import '../../domain/folder.dart';
import '../../domain/host.dart';
import '../../domain/remcode_session.dart';
import '../../domain/session_name.dart';
import '../../domain/session_shelf.dart';
import '../../domain/tmux_listing.dart';
import 'dialogs.dart';
import 'password_field.dart';
import 'services.dart';
import 'theme.dart';

class HostPickerPage extends StatefulWidget {
  const HostPickerPage({super.key, required this.services, required this.adding});

  final Services services;
  final AddSession adding;

  @override
  State<HostPickerPage> createState() => _HostPickerPageState();
}

class _HostPickerPageState extends State<HostPickerPage> {
  late Future<List<Host>> _hosts = widget.services.hosts.load();

  Future<void> _delete(Host host) async {
    final endThemToo = await DialogDeleteChoice(widget.services.navigator).ask(host.displayName);
    if (endThemToo == null) return;
    await widget.services.actions.deleteHost(host, endThemToo: endThemToo);
    final remaining = await widget.services.hosts.load();
    if (remaining.any(host.isAtSameAddressAs)) return;
    widget.services.forgetLink(host);
    await widget.services.vault.forget(host);
    await widget.services.keys.forget(host);
    if (!mounted) return;
    setState(() {
      _hosts = Future.value(remaining);
    });
  }

  void _hostActions(Host host) => showModalBottomSheet<void>(
        context: context,
        builder: (sheet) => SafeArea(
          child: ListTile(
            key: const ValueKey('host-delete'),
            leading: const Icon(Icons.delete_outline),
            title: Text('Delete ${host.displayName}'),
            onTap: () {
              Navigator.of(sheet).pop();
              _delete(host);
            },
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    const palette = Palette();
    return Scaffold(
      appBar: AppBar(title: const Text('Choose a host')),
      body: FutureBuilder<List<Host>>(
        future: _hosts,
        builder: (context, snapshot) => ListView(
          children: [
            for (final (index, host) in (snapshot.data ?? const <Host>[]).indexed)
              GestureDetector(
                key: ValueKey('host-$index'),
                onLongPressUp: () => _hostActions(host),
                child: ListTile(
                  leading: Icon(Icons.computer, color: palette.accent),
                  title: Text(host.displayName),
                  subtitle: Text(host.address, style: TextStyle(color: palette.muted)),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => SessionFormPage(services: widget.services, adding: widget.adding, host: host),
                  )),
                  trailing: IconButton(
                    tooltip: 'Host options',
                    onPressed: () => _hostActions(host),
                    icon: const Icon(Icons.more_vert),
                  ),
                ),
              ),
            ListTile(
              key: const ValueKey('new-host'),
              leading: Icon(Icons.add, color: palette.accent),
              title: const Text('New host'),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => NewHostPage(services: widget.services, adding: widget.adding),
              )),
            ),
          ],
        ),
      ),
    );
  }
}

class NewHostPage extends StatefulWidget {
  const NewHostPage({super.key, required this.services, required this.adding});

  final Services services;
  final AddSession adding;

  @override
  State<NewHostPage> createState() => _NewHostPageState();
}

class _NewHostPageState extends State<NewHostPage> {
  final _label = TextEditingController();
  final _hostname = TextEditingController();
  final _username = TextEditingController();
  final _port = TextEditingController(text: HostForm.blank().port);
  Set<HostProblem> _problems = {};

  HostForm get _form => HostForm(label: _label.text, hostname: _hostname.text, username: _username.text, port: _port.text);

  void _save() {
    final outcome = _form.submit();
    if (outcome is HostRefused) {
      setState(() => _problems = outcome.problems);
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _passwordPage()));
  }

  Widget _passwordPage() => PasswordPage(
        title: (_form.submit() as HostAccepted).host.address,
        onPassword: (password) async {
          final navigator = Navigator.of(context);
          final host = await widget.adding.newHost(_form, password: password);
          if (host == null) return;
          await navigator.pushReplacement(MaterialPageRoute<void>(
            builder: (_) => SessionFormPage(services: widget.services, adding: widget.adding, host: host),
          ));
        },
      );

  @override
  void dispose() {
    for (final controller in [_label, _hostname, _username, _port]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('New host')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(key: const ValueKey('host-label'), controller: _label, decoration: const InputDecoration(labelText: 'Label (optional)')),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('host-hostname'),
              controller: _hostname,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.next,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: 'Tailscale name',
                errorText: _problems.contains(HostProblem.missingHostname) ? 'Needed' : null,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('host-username'),
              controller: _username,
              textInputAction: TextInputAction.next,
              enableSuggestions: false,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: 'Username',
                errorText: _problems.contains(HostProblem.missingUsername) ? 'Needed' : null,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('host-port'),
              controller: _port,
              onSubmitted: (_) => _save(),
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Port',
                errorText: _problems.contains(HostProblem.portOutOfRange) ? 'From 1 to 65535' : null,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(key: const ValueKey('host-save'), onPressed: _save, child: const Text('Next')),
          ],
        ),
      );
}

class PasswordPage extends StatelessWidget {
  const PasswordPage({super.key, required this.title, required this.onPassword});

  final String title;
  final Future<void> Function(String password) onPassword;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Use your fingerprint or screen lock to save this password on your phone.'),
              const SizedBox(height: 16),
              PasswordField(onSubmitted: onPassword),
            ],
          ),
        ),
      );
}

class SessionFormPage extends StatefulWidget {
  const SessionFormPage({super.key, required this.services, required this.adding, required this.host, this.editing});

  final Services services;
  final AddSession adding;
  final Host host;
  final RemcodeSession? editing;

  @override
  State<SessionFormPage> createState() => _SessionFormPageState();
}

class _SessionFormPageState extends State<SessionFormPage> {
  late final _name = TextEditingController(text: widget.editing?.name.text ?? '');
  late final _command = TextEditingController(text: widget.editing?.command ?? SessionShelf.commandsOffered.first);
  late final _folder = TextEditingController(text: widget.editing?.folder.text ?? '~');
  TmuxListing? _running;
  Set<String> _added = {};
  String? _problem;

  bool get _isEditing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    if (!_isEditing) _loadRunning();
  }

  Future<void> _loadRunning() async {
    try {
      final running = await widget.adding.pickHost(widget.host);
      final added = await widget.adding.alreadyAdded(widget.host);
      if (!mounted) return;
      setState(() {
        _running = running;
        _added = added;
      });
    } on Object catch (error) {
      if (mounted) setState(() => _problem = 'Could not list the sessions on ${widget.host.displayName}: $error');
    }
  }

  Future<void> _pick(String name) async {
    final draft = await widget.adding.draftFromRunning(widget.host, name);
    if (!mounted) return;
    setState(() {
      _name.text = draft.name;
      _command.text = draft.command;
      _folder.text = draft.folder;
    });
  }

  Future<void> _submit() async {
    final navigator = Navigator.of(context);
    final outcome = _isEditing
        ? await widget.services.actions.edit(widget.editing!,
            name: SessionName(_name.text), command: _command.text, folder: Folder(_folder.text))
        : await widget.adding.finish(SessionDraft(host: widget.host, name: _name.text, command: _command.text, folder: _folder.text));
    final problem = <(bool, String?)>[
      (outcome is SomethingMissing, 'A name, a command and a folder are all needed.'),
      (outcome is InvalidName, 'A name may hold only letters, digits, - and _.'),
      (outcome is NameTaken, 'That name is already used on ${widget.host.displayName}.'),
      (true, null),
    ].firstWhere((check) => check.$1).$2;
    if (problem != null) {
      setState(() => _problem = problem);
      return;
    }
    if (_isEditing && mounted) navigator.popUntil((route) => route.isFirst);
  }

  @override
  void dispose() {
    for (final controller in [_name, _command, _folder]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const palette = Palette();
    final running = _running;
    return Scaffold(
      appBar: AppBar(title: Text(_isEditing ? 'Edit ${widget.editing!.name}' : 'New session on ${widget.host.displayName}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (running is RunningSessions && running.sessions.isNotEmpty) ...[
            Text('Running on ${widget.host.displayName}', style: TextStyle(color: palette.muted)),
            for (final session in running.sessions)
              ListTile(
                key: ValueKey('running-${session.name}'),
                leading: Icon(Icons.play_arrow, color: palette.accent),
                title: Text(session.name),
                subtitle: Text(
                  '${session.windows} window${session.windows == 1 ? '' : 's'}'
                  '${session.attachedClients > 0 ? ' · attached' : ''}'
                  '${_added.contains(session.name) ? ' · already added' : ''}',
                  style: TextStyle(color: palette.muted),
                ),
                onTap: () => _pick(session.name),
              ),
            const Divider(),
          ],
          if (running?.problem != null) Text(running!.problem!, style: TextStyle(color: palette.danger)),
          TextField(
            key: const ValueKey('session-name'),
            controller: _name,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Name', hintText: 'api-work'),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('session-command'),
            controller: _command,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Command'),
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final command in SessionShelf.commandsOffered)
                ActionChip(label: Text(command), onPressed: () => setState(() => _command.text = command)),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('session-folder'),
            controller: _folder,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Folder on the host', hintText: '~/Code/project'),
          ),
          if (_problem != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_problem!, style: TextStyle(color: palette.danger))),
          const SizedBox(height: 20),
          FilledButton(key: const ValueKey('session-add'), onPressed: _submit, child: Text(_isEditing ? 'Save' : 'Add and open')),
        ],
      ),
    );
  }
}
