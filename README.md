# remcode

### The AI agnostic app that connects to your agentic session from an Android device
----
Allows connection to claude / opencode / codex / anything else you care to imagine - on the go using your own environment. 

remcode has been designed for a CLI setup where there's a dedicated computer / VM that has tmux, tailscale, and coding agents installed.

The app itself is Android, and it either automatically sets up or connects to a tmux session. If you have one running, it'll join it. If nothing is running it'll start a tmux session and automatically spin up your agent, connecting over SSH (I use Tailscale for name resolution, though any VPN works).

#### Works With...
I am using this app every day to nudge my agents on Ubuntu, but this also works with any OS that runs tmux and ssh.
I have a private CI setup hooked up to my agentic workflow, which has many different agentic CLIs, so this app being able to hook into every one of them is very useful for me.

Please ensure that tmux, ssh, and your favourite agent(s) are installed and working before trying to connect with the app

p.s. it's a flutter app, so _should_ work with iOS, but at this point, that's untested.

#### Licence
[Apache 2.0](LICENSE)
