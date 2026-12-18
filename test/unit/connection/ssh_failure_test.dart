import 'dart:async';

import 'package:dartssh2/dartssh2.dart';
import 'package:glados/glados.dart';
import 'package:remcode/adapter/ssh/dartssh_port.dart';
import 'package:remcode/domain/connection.dart';

void main() {
  test('only an explicit authentication failure prompts for a new password', () {
    expect(FailureReading(SSHAuthFailError('denied')).failure, WrongPassword());
    expect(FailureReading(SSHAuthAbortError('socket disconnected')).failure, Unreachable());
    expect(FailureReading(SSHAuthAbortError('aborted', SSHHandshakeError('timed out'))).failure, TimedOut());
    expect(FailureReading(TimeoutException('deadline')).failure, TimedOut());
  });
}
