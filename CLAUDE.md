# remcode

A Flutter app, Android first, that reaches the owner's tmux sessions over SSH
through Tailscale, so a conversation with an LLM CLI (Claude Code, opencode, Codex CLI)
can carry on from a phone. Detaching never ends a session.

Rules carried over from JEBOL's CLAUDE.md and the owner's standing feedback,
adapted to Dart. Where a rule here and the harness disagree, this file wins.

## How work is done here, in this order

1. **The spec, elicited.** Behaviour is drawn out of the owner with the Allium
   plugin's `/allium:elicit`, one question at a time, into `spec/*.allium`,
   and checked with `scripts/check-spec.sh` (`allium check` and `allium
   analyse`). A change to an existing spec goes through `/allium:tend`.
2. **The obligations.** `allium plan spec/` derives the test obligations;
   `docs/obligations.md` lists each one beside the test that discharges it,
   or the literal `(none)` with a one-line reason.
3. **Failing tests.** Unit tests and end-to-end tests are written against the
   obligations and run red before any production code exists for them.
4. **The code.** Only enough to turn the tests green.
5. **Validation against the architecture.** `test/architecture/` must pass:
   the dependency rule, no top-level or static helpers, no switch ladders,
   no comments. Then read every new name against the naming rule.
6. **Commit.** Only once every suite the change touches has run and passed.

Present the plan and get it agreed before step 3. Research needs no
permission; production edits do. "Do it" is not permission to skip the plan.

## Architecture: hexagonal

```
lib/domain/        pure Dart. Entities, values, rules. No IO.
lib/application/   use cases, and the ports they need (abstract classes).
lib/adapter/       everything that touches the world: dartssh2, xterm,
                   shared_preferences, Flutter widgets, the Android platform.
lib/main.dart      the composition root: builds adapters, hands them in.
```

The dependency rule, enforced by `test/architecture/dependency_rule_test.dart`:

- `domain` imports nothing but `dart:core`, `dart:async`, `dart:collection`,
  `dart:convert`, `dart:typed_data` and other `domain` files. No `dart:io`, no
  `package:flutter`, no `package:material_ui`, no third-party package.
- `application` imports `domain` and itself, never `adapter`, never Flutter.
- `adapter` may import anything. Only `main.dart` wires adapters together.

**No static helpers.** No top-level functions and no `static` methods outside
a named constructor or `const` value. Behaviour lives on the object that owns
the data: quoting belongs to a `ShellWord`, sanitising to a `SessionName`.
`main()` is the one top-level function.

**No switch ladders.** A `switch` or an `if`/`else if` chain that dispatches on
a kind is a missing polymorphic method: give each kind a class and the
behaviour. A `switch` over a sealed type is allowed only where the cases
are data, not behaviour, and never more than four arms.

**No pattern without a second use.** A port exists because the domain or the
application needs something from outside, not in case it might.

## Editing files: use Edit and Write, never a script

No `python3 - <<'PY'` heredocs and no `sed -i` to rewrite source. Use `Edit`
for a change and `Write` for a new or replaced file. Batch by making several
`Edit` calls, not by writing a program that edits.

## Searching

Prefer the IntelliJ MCP (`mcp__intellij-index__*`) when the project is open
in the IDE. After editing Dart, run `flutter analyze` before the test suites:
it answers in seconds.

## Names: a method name is a message, not a sentence

You are sending the receiver a message, and the name is the message. A
command or a question, not prose: no `a`, `an`, `the` (`scanTheItem` is
`scanItem`). A predicate keeps its article where the article is the
question (`isAFile`). The verb is the operation: no hedges like `may`, no
metaphors. A trailing `Of` belongs only to a static constructor idiom. If
the shorter name loses meaning, keep the longer one.

Test names are outside this rule: a test describes behaviour, and a
sentence belongs there.

## Comments: never

No code comments and no doc comments in new code, public types included.
Names carry the meaning; what a name cannot carry goes in `docs/`. After every
batch of edits, sweep for `//` and `///` in the diff and in untracked files.
The one exception: a single-line signpost in `lib/` where tidying the code
would break it.

Tests carry no comments at all. The test's description says what it asserts.

## Tests

| Suite | Where | What is in it |
| --- | --- | --- |
| unit | `test/unit/` | domain and application, driven through fake ports. No Flutter binding, no network |
| architecture | `test/architecture/` | the dependency rule and the code-shape rules above |
| widget | `test/widget/` | adapter widgets against fake ports |
| end-to-end | `integration_test/` | the installed app on an Android emulator against an SSH server and a real tmux the test run starts itself |

`scripts/all-tests.sh` runs the spec check, `flutter analyze`, unit,
architecture, widget, then end-to-end. That is the run that earns a commit.

- **Check-ins are earnt.** No commit, and no "done", until every suite the
  change touches has run and passed, end-to-end included. Say plainly which
  suites ran and which did not.
- **A flake is a fail.** A run that fails and then passes on a re-run is
  still a failure until its cause is found.
- **Zero bugs.** A bug found mid-task is fixed in the same session with its
  own test, not parked.
- **No tests against outside hosts.** Every server a test talks to is one the
  test run starts itself. A live host is a hand-run probe, never a test.
- **Coverage is a list of boundaries, not a count.** Test either side of
  every boundary the code changes behaviour at.

## Commits

Commit to `main`, never branch, and add no attribution trailers.

## Releases

`scripts/release.sh` builds the signed APK into `build/release/` and checks
its certificate, version and checksum. Raise `version` in `pubspec.yaml`
first, both the name and the build number. The key is in
`~/.local/share/remcode/signing/`, never in the repo; without it a release
build stops. An APK signed by any other key cannot update an installed app.

## Toolchains

Flutter is at `~/flutter` (stable). The Android SDK is at `~/Android/Sdk`.

The end-to-end suite's SSH server is a container the run builds and starts
itself: Alpine with `openssh`, `tmux` and a test user, from a Dockerfile in
`integration_test/server/`, on Ubuntu's `docker.io` running **rootless**
(`scripts/setup-docker-rootless.sh`). No system daemon, no root socket, no
`docker` group. The emulator reaches it at `10.0.2.2`.

The app supports Android API 31 and up (`minSdk = 31`). The end-to-end suite
runs on remcode's own AVDs: `remcode-api35-phone` (Pixel 8, API 35, x86_64)
and `remcode-api31-phone` (API 31, the oldest supported). Never start, stop
or install onto the `jebol-*` AVDs: JEBOL's tests run on them.

Every touch target is at least 48dp in both directions, Android's minimum,
and a widget test enforces it.

Runtime dependencies are `dartssh2`, `xterm`, `shared_preferences`,
`wakelock_plus` and `biometric_storage`. A new one is agreed with the owner
first.
Installing vendor toolchains, SDKs and emulator images needs no permission.
Never download and run a prebuilt binary to get reference answers.
