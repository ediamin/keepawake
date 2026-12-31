<p align="center">
  <img src="docs/images/icon.svg" width="128" alt="Keep Awake icon: a steaming mug with open eyes">
</p>

# Keep Awake

Keep Awake is a small macOS menu bar app with a command line tool, `keepawake`. It stops your Mac from going to sleep
and its display from turning off, for as long as you choose. You can control it with a click, and scripts and AI agents
such as Claude Code and Codex can control it with a command.

## The problem

AI coding agents, builds and downloads can run for a long time with nobody at the keyboard. macOS sees an idle Mac,
turns the display off and goes to sleep, and the work stops halfway. Changing the system sleep settings fixes that,
but then you must remember to change them back.

## How it works

- The menu bar app asks macOS to stay awake by holding two IOKit power assertions, `PreventUserIdleDisplaySleep` and
  `PreventUserIdleSystemSleep`. It holds them only while Keep Awake is on, and never changes your system settings.
- The `keepawake` command talks to the app over a Unix domain socket that only your user account can open. It reports
  success only after the app confirms the change.
- The app is the only place that stores the state, so the icon and the command always agree.
- The assertions go away when you turn Keep Awake off, when the time limit ends, and when the app quits or crashes.
  The app always starts in the off state.

There are no third-party dependencies, and the app makes no network connections.

## Requirements

- macOS 13 or later is the build target. It was tested only on macOS 27.2.1 on Apple silicon.
- Swift 5.9 or later, from the Xcode Command Line Tools or full Xcode. It was built only with Swift 6.4.2 from the
  Command Line Tools. If you do not have them, run `xcode-select --install`.
- `~/.local/bin` or `~/bin` must exist and be on your `PATH`.

## Install

```bash
git clone https://github.com/ediamin/keepawake.git
cd keepawake
./scripts/install.sh
```

The script builds the app, signs it ad hoc, installs `~/Applications/Keep Awake.app`, links `keepawake` into the
folder on your `PATH`, and opens the app in the off state. It does not use `sudo`. To update, run `git pull` and then
the script again.

## Use the menu bar icon

| Icon | State | Meaning |
|---|---|---|
| <img src="docs/images/menubar-active.png" width="32" alt="Filled cup icon in the menu bar"> | Active (on) | The display stays on and the Mac does not go to sleep on its own. Closing the laptop lid still puts it to sleep. |
| <img src="docs/images/menubar-inactive.png" width="32" alt="Moon icon in the menu bar"> | Inactive (off) | Keep Awake does nothing. The Mac follows its normal sleep and display settings. |

- **Left click** turns Keep Awake on or off.
- **Right click** opens a menu with the current state, "Keep awake for" (30 minutes, 1, 2 or 4 hours),
  "Launch at login" (off by default) and Quit.

macOS does not let an app choose the position of its icon. To move it, hold Command and drag it.
If the menu bar is full, macOS may hide the icon behind a `«` button.

## Use the command

| Command | What it does |
|---|---|
| `keepawake on` | Turns on with no time limit. |
| `keepawake on --for 2h` | Turns on for a limited time. |
| `keepawake off` | Turns off. |
| `keepawake toggle` | Switches between on and off. |
| `keepawake status` | Shows the state. |
| `keepawake --help` | Shows the help. |

- Durations look like `45s`, `30m`, `2h` or `1h30m`, from `1s` to `720h`. The unit is required.
- Running `on` again replaces the earlier time limit. Without `--for`, it removes the limit.
- `on` and `toggle` open the app if it is not running. `off` and `status` never open it.
- The command never asks for input.

### JSON output

Add `--json` to `on`, `off`, `toggle` or `status`:

```console
$ keepawake on --for 2h --json
{"app_running":true,"expires_at":"2026-12-24T14:09:10Z","ok":true,"remaining_seconds":7200,"state":"on"}
$ keepawake off --json
{"app_running":true,"ok":true,"state":"off"}
```

`expires_at` and `remaining_seconds` appear only when there is a time limit. A failure looks like this:

```json
{"error":"unknown command: nap. See keepawake --help","ok":false}
```

### Exit codes

| Code | Meaning |
|---|---|
| 0 | Done. `status` exits with 0 for both on and off, so read its output. |
| 1 | The app reported an error. |
| 2 | Wrong usage. |
| 3 | The app could not be opened. |
| 4 | The app could not be reached or did not confirm. |

## Use with AI agents

Paste this into the `CLAUDE.md` (Claude Code) or `AGENTS.md` (Codex) of a project, or into your global one:

```markdown
## Keep the Mac awake

Before a task that may run longer than a few minutes, run `keepawake status --json`.
- If the state is `off`, run `keepawake on --for 2h`, with a duration that fits the task. Run `keepawake off` when the task ends.
- If the state is `on`, someone else turned it on. Leave it as it is, and do not turn it off when the task ends.
Always use `--for`, so the Mac can sleep again if you stop early. Exit code 0 means the app confirmed the change.
If the command fails, tell me and continue with the task.
```

- **Claude Code:** the command worked from Claude Code's shell on the test Mac. If you turn on its sandbox, the sandbox
  may block the socket. That was not tested.
- **Codex:** not tested. The help of `codex sandbox` (0.180.0-alpha.5.1) lists an `--allow-unix-socket` option, which
  suggests that its sandbox blocks Unix sockets unless they are allowed. If `keepawake` exits with 3 or 4 inside Codex,
  approve running it outside the sandbox.

The socket is `~/Library/Application Support/KeepAwake/control.sock`.

## Limits

- **Closing the laptop lid still puts the Mac to sleep.** Power assertions only stop idle sleep. Choosing Sleep from
  the Apple menu also still works.
- There is one shared state for you and all agents. When one agent runs `off`, it is off for everyone.
- The mouse clicks and "Launch at login" have no automated tests.

## Tests

```bash
./scripts/test.sh   # Unit tests: durations, arguments, protocol and socket
./scripts/e2e.sh    # End-to-end checks of the installed app
```

`e2e.sh` compares the state with `pmset -g assertions`, which only reads. It turns Keep Awake on and off, quits and
reopens the app several times, and leaves it running and off.

## Uninstall

```bash
./scripts/uninstall.sh
```

This quits the app and removes it, its login item, the `keepawake` link and the socket folder.

## Project layout

| Path | Contents |
|---|---|
| `Sources/KeepAwakeApp` | The menu bar app, the power assertions and the socket server |
| `Sources/keepawake` | The command line tool |
| `Sources/KeepAwakeCore` | Shared code: durations, arguments, protocol and socket |
| `Tests/KeepAwakeCoreTests` | Unit tests |
| `docs/images` | Images for this README |
| `scripts` | Install, uninstall and test scripts, and the app's `Info.plist` |
