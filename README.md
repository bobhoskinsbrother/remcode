# remcode

An Android terminal for connecting to tmux sessions over SSH through Tailscale.

## Using Codex CLI

Install and sign in to Codex CLI on the SSH host. Check that running `codex`
inside tmux opens the CLI. In remcode, create a session, tap **codex** under
**Command**, enter the project folder on the host, and tap **Add and open**.
You can also select a running tmux session from the host’s list.

Detach to leave Codex running. Opening the saved session reconnects to
that process while its tmux session still exists.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
