# Keep Awake

A macOS menu bar app and a command, `keepawake`, that stop the Mac from sleeping and the display from turning off.
The app holds the state, so the icon and the command always agree. It starts in the off state.

Needs macOS 13 or later. Builds with the Xcode Command Line Tools alone, with no third-party dependencies.

## Install

```bash
./scripts/install.sh
```

This builds the app, signs it ad hoc, puts it in `~/Applications/Keep Awake.app`, and links `keepawake` into
`~/.local/bin` or `~/bin`, whichever is on `PATH`. To remove everything, run `./scripts/uninstall.sh`.

## Menu bar

- Left click: turn on or off. A moon means off, a filled cup means on.
- Right click: state, "Keep awake for" 30 minutes, 1, 2 or 4 hours, "Launch at login" and Quit.

To move the icon, hold Command and drag it. macOS does not let apps choose their position.

## Command

```
keepawake on [--for 2h] [--json]
keepawake off [--json]
keepawake toggle [--json]
keepawake status [--json]
```

`on` and `toggle` open the app if needed. `off` and `status` never open it. Running `on` again replaces the earlier
time limit, and `on` without `--for` has no limit. Durations look like `45s`, `30m`, `2h` or `1h30m`, up to `720h`.

| Exit code | Meaning |
|---|---|
| 0 | Done. `status` exits 0 for both on and off, so read its output. |
| 1 | The app reported an error. |
| 2 | Wrong usage. |
| 3 | The app could not be opened. |
| 4 | The app could not be reached or did not confirm. |

JSON output has `ok`, and on success `state` (`"on"` or `"off"`) and `app_running`. With a time limit it also has
`expires_at` and `remaining_seconds`. On failure it has `error`.

## Snippet for CLAUDE.md or AGENTS.md

```markdown
## Keep the Mac awake

Before a task that may run longer than a few minutes, run `keepawake on --for 2h`, with a duration that fits the task.
When the task ends, run `keepawake off`, unless `keepawake status --json` showed that it was already on before you started.
Always use `--for`, so the Mac can sleep again if you stop early. Exit code 0 means the app confirmed the change.
If the command fails, tell me and continue with the task.
```

There is one shared state: `off` from one agent also turns it off for every other agent and for you.

## Limits

- **Closing the laptop lid still puts the Mac to sleep.** Power assertions only stop idle sleep. Choosing Sleep from
  the Apple menu and a very low battery also still sleep the Mac.
- An agent sandbox can block the command. It needs to connect to the socket
  `~/Library/Application Support/KeepAwake/control.sock`, and `on` may need to open the app.
  - Codex: the help of `codex sandbox` (0.180.0-alpha.5.1) has an `--allow-unix-socket` option, which suggests that
    its sandbox blocks Unix sockets unless they are allowed. This was not tested. If `keepawake` exits with 3 or 4
    inside Codex, approve running it outside the sandbox.

## Tests

```bash
./scripts/test.sh   # unit tests
./scripts/e2e.sh    # installed app, checked with pmset -g assertions
```

`e2e.sh` quits and reopens the app several times and leaves it running and off.
