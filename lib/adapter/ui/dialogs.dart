import 'package:material_ui/material_ui.dart';

import '../../application/ports.dart';
import '../../application/session_actions.dart';
import '../../domain/host.dart';
import '../../domain/remcode_session.dart';
import 'changed_key_warning.dart';
import 'end_confirmation.dart';

class DialogKeyQuestion implements KeyQuestion {
  DialogKeyQuestion(this.navigator);

  final GlobalKey<NavigatorState> navigator;

  @override
  Future<bool> warnHostChanged(Host host) => _ask(ChangedKeyWarning(hostName: host.displayName));

  @override
  Future<bool> confirmTrustingNewKey(Host host) => _ask(NewKeyConfirmation(hostName: host.displayName));

  Future<bool> _ask(Widget dialog) async {
    final context = navigator.currentContext;
    if (context == null) return false;
    return await showDialog<bool>(context: context, barrierDismissible: false, builder: (_) => dialog) ?? false;
  }
}

class DialogEndConfirmer implements EndConfirmer {
  DialogEndConfirmer(this.navigator);

  final GlobalKey<NavigatorState> navigator;

  @override
  Future<bool> confirmEnding(List<RemcodeSession> sessions) async {
    final context = navigator.currentContext;
    if (context == null) return false;
    final dialog = DialogRoute<bool>(
      context: context,
      builder: (_) => EndConfirmation(sessionNames: [for (final s in sessions) s.name.text]),
    );
    final confirmed = await Navigator.of(context).push(dialog);
    await dialog.completed;
    return confirmed ?? false;
  }
}

class DialogDeleteChoice {
  DialogDeleteChoice(this.navigator);

  final GlobalKey<NavigatorState> navigator;

  Future<bool?> ask(String what) async {
    final context = navigator.currentContext;
    if (context == null) return null;
    return showDialog<bool>(context: context, builder: (_) => DeleteChoice(what: what));
  }
}
