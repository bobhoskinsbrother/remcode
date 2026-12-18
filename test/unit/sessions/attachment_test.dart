import 'package:glados/glados.dart';
import 'package:remcode/domain/attachment.dart';
import 'package:remcode/domain/session_name.dart';
import 'package:remcode/domain/terminal_size.dart';

Attachment attaching() => Attachment(sessionName: SessionName('api'), size: TerminalSize(columns: 45, rows: 30));

void main() {
  group('Attachment fields', () {
    test('a new attachment is attaching, to its session, at its size, with the session running', () {
      final attachment = attaching();

      expect(attachment.status, AttachmentStatus.attaching);
      expect(attachment.sessionName, SessionName('api'));
      expect(attachment.size, TerminalSize(columns: 45, rows: 30));
      expect(attachment.sessionIsStillRunning, isTrue);
    });
  });

  group('transitions', () {
    test('TheFirstScreenMeansAttached: attaching -> attached', () {
      expect((attaching()..firstScreenDrawn()).status, AttachmentStatus.attached);
    });

    test('attaching -> detached', () {
      expect((attaching()..detach()).status, AttachmentStatus.detached);
    });

    test('attached -> detached', () {
      expect((attaching()..firstScreenDrawn()..detach()).status, AttachmentStatus.detached);
    });

    test('ARemadeLinkReattaches: detached -> attaching', () {
      expect((attaching()..detach()..reattach(linkIsOpen: true)).status, AttachmentStatus.attaching);
    });

    test('an undeclared transition is refused', () {
      expect(() => attaching().reattach(linkIsOpen: true), throwsA(isA<IllegalAttachmentMove>()));
      expect(() => (attaching()..detach()).firstScreenDrawn(), throwsA(isA<IllegalAttachmentMove>()));
      expect(() => (attaching()..firstScreenDrawn()).firstScreenDrawn(), throwsA(isA<IllegalAttachmentMove>()));
    });

    test('a further first screen while attached is ignored, not an error, since tmux redraws often', () {
      final attached = attaching()..firstScreenDrawn();

      expect(() => attached.screenDrawn(), returnsNormally);
      expect(attached.status, AttachmentStatus.attached);
    });
  });

  group('DetachingLeavesTheSessionRunning', () {
    test('detaching leaves the session marked running', () {
      expect((attaching()..firstScreenDrawn()..detach()).sessionIsStillRunning, isTrue);
    });
  });

  group('ADroppedLinkDetaches', () {
    test('a lost pty detaches with the session still running', () {
      final attachment = attaching()..firstScreenDrawn()..ptyLost();

      expect(attachment.status, AttachmentStatus.detached);
      expect(attachment.sessionIsStillRunning, isTrue);
    });
  });

  group('ASessionEndingOnTheHostIsSaid', () {
    test('the client exiting while connected detaches and records whether the session is still there', () {
      final gone = attaching()..firstScreenDrawn()..clientExited(sessionStillExists: false);

      expect(gone.status, AttachmentStatus.detached);
      expect(gone.sessionIsStillRunning, isFalse);
    });

    test('a session that ended cannot be reattached; the owner goes back to the list instead', () {
      final gone = attaching()..firstScreenDrawn()..clientExited(sessionStillExists: false);

      expect(() => gone.reattach(linkIsOpen: true), throwsA(isA<IllegalAttachmentMove>()));
    });
  });

  group('ARemadeLinkReattaches', () {
    test('an attachment that is not detached is not reattached', () {
      expect(() => (attaching()..firstScreenDrawn()).reattach(linkIsOpen: true), throwsA(isA<IllegalAttachmentMove>()));
    });

    test('a detached attachment is not reattached while the link is still down', () {
      final waiting = attaching()..firstScreenDrawn()..ptyLost();

      expect(() => waiting.reattach(linkIsOpen: false), throwsA(isA<IllegalAttachmentMove>()));
      expect(waiting.status, AttachmentStatus.detached);
    });

    test('a session that no longer runs is not reattached', () {
      final gone = attaching()..firstScreenDrawn()..clientExited(sessionStillExists: false);

      expect(() => gone.reattach(linkIsOpen: true), throwsA(isA<IllegalAttachmentMove>()));
    });
  });

  group('TheFirstScreenMeansAttached', () {
    test('a screen drawn while detached does not attach', () {
      final detached = attaching()..detach();

      expect(() => detached.firstScreenDrawn(), throwsA(isA<IllegalAttachmentMove>()));
      expect(detached.status, AttachmentStatus.detached);
    });
  });

  group('ADroppedLinkDetaches', () {
    test('a pty lost while already detached changes nothing', () {
      final detached = attaching()..detach();

      detached.ptyLost();

      expect(detached.status, AttachmentStatus.detached);
    });

    test('a pty closed by the phone itself is not a dropped link: the session is not marked gone', () {
      final left = attaching()..firstScreenDrawn()..detach();

      expect(left.sessionIsStillRunning, isTrue);
    });
  });

  group('random walks', () {
    Glados(any.list(any.intInRange(0, 5))).test('every walk stays on declared edges', (moves) {
      final attachment = attaching();
      for (final move in moves) {
        final before = attachment.status;
        try {
          [
            attachment.firstScreenDrawn,
            attachment.detach,
            () => attachment.reattach(linkIsOpen: true),
            attachment.ptyLost,
            () => attachment.clientExited(sessionStillExists: true),
          ][move]();
        } on IllegalAttachmentMove {
          expect(attachment.status, before);
          continue;
        }
        expect(Attachment.declaredEdges.contains((before, attachment.status)) || before == attachment.status, isTrue);
      }
    });
  });
}
