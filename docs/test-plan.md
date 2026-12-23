# Test plan

The kinds of test remcode needs, and the boundaries each number in the spec
puts there. `docs/obligations.md` is the list derived from the spec; this is
the rest. Every row gets the test that covers it beside it, or `(none)` and
a one-line reason. The question is "what has no test", never "is this
covered".

`/allium:propagate` generates the spec-derived tests (rule success and
failure, invariants, transitions, surfaces). Everything else here is
written by hand, and every test runs red before the code it covers exists.

## Techniques

| Technique | What it covers in remcode | Suite |
| --- | --- | --- |
| Boundary values | Every number in the spec, at, below and above it (list below) | unit, e2e |
| Equivalence classes | Valid, empty and duplicate names and names with `.` or `:`. Absolute folders, `~`, `~/x`, spaces, quotes and missing folders. Commands include claude, opencode, codex, custom and missing commands. Ports include 0, 1, 22, 65535, 65536 and blank | unit |
| Decision tables | Opening the app: password saved? × closed by Android? × unlocked within 5 minutes? × fingerprint enrolled? Opening a session: tmux session there? × folder there? × tmux installed? | unit, e2e |
| State transitions | Connection and Attachment: every legal edge, every illegal one refused, terminal states stay terminal | unit |
| Properties | Over random sequences of actions: no session ends unconfirmed, the list stays ordered, names stay tmux-safe, the password never reaches plain storage, any text survives being split across packets | unit |
| Contracts | Each fake port behaves as its real adapter does: SSH, pty, storage, biometrics | unit, integration |
| Integration | dartssh2 against the test sshd; tmux commands with awkward names and paths; Keystore save and release on the emulator | integration |
| End to end | First run, fingerprint return, switching, taking over a running session, edit, delete, end | e2e |
| Error paths | Wrong password, changed key, no tmux, missing folder, missing command, unreachable host, handshake timeout | unit, e2e |
| Fault injection | Pause the server container, kill sshd mid-session, emulator network off, regenerate the host key, change the password | e2e |
| Lifecycle | Background and back, process death, rotation during output, keyboard up and down, screen timeout | e2e |
| Concurrency | Laptop and phone attached together, a swipe during streaming output, typing while scrolled back, Send while reconnecting, two quick switches | unit, e2e |
| Security | Password absent from preferences, files, logcat and scrollback; nothing sent after a refused key, checked in the sshd log; the Keystore key demands user authentication; a cloud backup and a move to a new phone copy nothing (`scripts/check-backup.sh`, run from the computer because a backup stops the app) | e2e |
| Golden images | Empty screen, session list, strip with Ctrl held, terminal in both orientations, the connection banners. The owner approves each once | widget |
| Accessibility | Every touch target at least 48dp each way, screen-reader labels on the strip and the floating button, contrast, a large system font | widget |
| Compatibility | Small, Pixel 8 and large widths; API 31 and API 35; gesture and button navigation | e2e |
| Unicode | Box drawing and emoji, wide characters, a character split at every byte, non-ASCII typed with Ctrl held | unit, e2e |
| Performance | A large burst of streaming output with no dropped frames; an hour-long session with keep-alives and the screen on | e2e, by hand at first |
| Fuzz | Random tmux listing output and random terminal bytes do not crash anything | unit |
| Smoke | Open, connect, type, detach: run first, so a broken build fails fast | e2e |
| Architecture | The dependency rule, no static helpers, no switch ladders, no comments, `flutter analyze` | architecture |
| By hand | The look, Gboard and voice typing, Claude Code, opencode and Codex CLI over Tailscale | the owner |

Not yet: mutation testing, once the suite is stable.

## Boundaries

| Boundary | Values | Test |
| --- | --- | --- |
| Port | 0, 1, 22, 65535, 65536, blank | test/unit/hosts/host_form_test.dart |
| Retry window | a failure at 29.999, 30 and 30.001 seconds; every millisecond from 0 to 60s by property; the attempt at 27s retried at 30s, which gives up | test/unit/connection/connector_test.dart |
| Retry interval | 3 seconds between attempts | test/unit/connection/connector_test.dart |
| Unlock standing in for the fingerprint | 4:59, 5:00, 5:01 after unlocking; no unlock time known | test/unit/connection/app_opening_test.dart |
| Text size after a pinch | 7.9, 8, 24, 24.1; pinches either side of both ends | test/unit/terminal/gestures_test.dart |
| Touch versus scroll | 11, 12, 13 pixels, both directions | test/unit/terminal/gestures_test.dart |
| Swipe length | zero lines, exactly one line height, a slow drag of 1px moves | test/unit/terminal/gestures_test.dart |
| Strip keys | 48dp; 479, 480 and 481dp for ten keys; 320, 393, 412 and 900dp widths | test/unit/terminal/gestures_test.dart, test/widget/key_strip_test.dart |
| Session name | empty, one character, 500 characters (tmux sets no limit) | test/unit/sessions/session_values_test.dart |
| Message box | empty, one character, 100,000 characters | test/unit/terminal/terminal_session_test.dart |
| Session list | 0, 1, 2 sessions; two with the same last-connected time; only never-connected ones | test/unit/sessions/session_shelf_test.dart, test/unit/sessions/session_switcher_test.dart |
| Last-connected wording | 30s, 1m, 59m, 1h, 23h, 1d | test/unit/sessions/session_switcher_test.dart |
| Running tmux sessions on a host | 0, 1, 50; one window and several | test/unit/sessions/tmux_listing_test.dart, test/unit/sessions/add_session_test.dart |
| Terminal size | the laid-out size at any width and height by property; landscape on the device | test/unit/sessions/open_session_test.dart, integration_test/terminal_test.dart |
| UTF-8 | a character split at every byte position | test/unit/terminal/terminal_session_test.dart |

## Known gaps

| Gap | Why | Covered instead by |
| --- | --- | --- |
| Android closing the app mid-session, end to end | killing the app's process also kills the on-device test that would check what happens next | the decision table in test/unit/connection/app_opening_test.dart; by hand on the phone |
| Live Claude Code, opencode and Codex CLI conversations | they need credentials and the network | the stand-ins and manual testing |
| Hour-long soak and frame timing | not automated yet | by hand at first |

## Stand-ins

The end-to-end suite runs three local programs in the SSH server container.
The Claude Code stand-in writes a long history into the terminal. The
opencode stand-in takes the whole screen and asks for the mouse. The Codex
CLI stand-in numbers each turn so the test can check that detaching and
reopening a session preserves the conversation.
