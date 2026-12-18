import 'session_name.dart';
import 'terminal_size.dart';

enum AttachmentStatus { attaching, attached, detached }

class IllegalAttachmentMove implements Exception {
  IllegalAttachmentMove(this.from, this.move);

  final AttachmentStatus from;
  final String move;

  @override
  String toString() => 'IllegalAttachmentMove($move from ${from.name})';
}

class Attachment {
  Attachment({required this.sessionName, required this.size});

  static const declaredEdges = {
    (AttachmentStatus.attaching, AttachmentStatus.attached),
    (AttachmentStatus.attaching, AttachmentStatus.detached),
    (AttachmentStatus.attached, AttachmentStatus.detached),
    (AttachmentStatus.detached, AttachmentStatus.attaching),
  };

  final SessionName sessionName;
  TerminalSize size;
  AttachmentStatus _status = AttachmentStatus.attaching;
  bool _sessionIsStillRunning = true;

  AttachmentStatus get status => _status;

  bool get sessionIsStillRunning => _sessionIsStillRunning;

  bool get isLive => _status != AttachmentStatus.detached;

  void firstScreenDrawn() {
    _require(_status == AttachmentStatus.attaching, 'firstScreenDrawn');
    _status = AttachmentStatus.attached;
  }

  void screenDrawn() {
    if (_status == AttachmentStatus.attaching) _status = AttachmentStatus.attached;
  }

  void detach() {
    _require(isLive, 'detach');
    _status = AttachmentStatus.detached;
  }

  void ptyLost() {
    if (isLive) _status = AttachmentStatus.detached;
  }

  void clientExited({required bool sessionStillExists}) {
    _require(_status == AttachmentStatus.attached, 'clientExited');
    _status = AttachmentStatus.detached;
    _sessionIsStillRunning = sessionStillExists;
  }

  void reattach({required bool linkIsOpen}) {
    _require(_status == AttachmentStatus.detached && linkIsOpen && _sessionIsStillRunning, 'reattach');
    _status = AttachmentStatus.attaching;
  }

  void _require(bool allowed, String move) {
    if (!allowed) throw IllegalAttachmentMove(_status, move);
  }
}
