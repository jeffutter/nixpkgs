---
name: ios-sim-drive
description: 'Drive iOS simulators with axe through the `simdrive` CLI - dump the accessibility tree, tap by label, tab or id, scroll until an element is centred, swipe, relaunch an app with launch arguments and environment, reboot a stuck simulator - on several simulators at once. Also the Python library (simlib) that the other simulator skills build on. Use for any task that taps through an iOS app in the simulator, or before writing a new simulator script.'
---

# ios-sim-drive

`simdrive` drives every `--udid` at once, in parallel, with one log line prefix per simulator.

## Run it bare

`simdrive`, `axe` and `xcrun simctl` are sandbox-excluded only as a bare, single command. Chained with another
command, piped, redirected or wrapped in a script, they run sandboxed and CoreSimulator calls fail.

- Do: `simdrive dump --udid A`
- Do not: `simdrive dump --udid A | rg Odds`, `cd x && simdrive ...`, `python3 .../simdrive.py ...`

Large output comes back as a saved file path; read that file with a second command.

`~/bin/simdrive` comes from home-manager (`hosts/work/home.nix`). It runs `scripts/simdrive.py` from the Nix store.
An edit to the scripts takes effect after `~/bin/rebuild`. The wrapper puts ffmpeg and tesseract on PATH and the simulator
skills' `scripts/` folders on PYTHONPATH. axe comes from Homebrew.

## Find the simulators

```bash
xcrun simctl list devices booted
```

## Commands

```bash
simdrive dump --udid A                      # type x y w h label identifier, top to bottom
simdrive dump --udid A --raw 'Settings'     # every attribute of matching nodes, with their path and children
simdrive tap --udid A --label 'Continue'    # a label starting with '-' works too
simdrive tap --udid A --tab Search          # tab bar item; skips a back button with the same label
simdrive tap --udid A --id com.example.app.search_back_button
simdrive scroll-to --udid A --label 'General' --tap
simdrive swipe --udid A --fraction 0.35     # negative scrolls back up
simdrive launch --udid A --bundle com.example.app --env KEY=VALUE --wait-for Home \
  --dismiss 'Allow While Using App' -- -some_launch_arg YES
simdrive reboot --udid A
```

`launch --env` reaches the app's environment through simctl's `SIMCTL_CHILD_` prefix. Launch arguments after `--`
land in the app's UserDefaults argument domain (`-key value`).

`simdrive record` and `simdrive compare` run the `ios-sim-record` and `ios-sim-compare` skills.

## Gotchas

- **Tab bar ignores taps, even after a relaunch.** Seen on one simulator with no other symptom. `simdrive reboot`
  fixed it; relaunching the app did not.
- **Read positions only after scrolling stops.** `settled_elements()` reads until two reads agree. Reading during
  momentum gives positions that are stale by the time you tap.
- **Correct with slow drags.** A fast swipe flings the list on; `swipe(fraction, duration=1.5)` moves it by about
  the dragged distance. `scroll_until` re-centres this way and reverses at the end of a list.
- **Only on-screen elements are returned.** A cell below the fold does not exist until you scroll to it.
- **Duplicate labels.** `axe tap --label` taps the first match. Use `--tab` for tab items, or `--id`.
- **`describe-ui` can be about 1 MB.** Use `dump` or the library, not raw `axe describe-ui` in the transcript.
- **System alerts belong to SpringBoard** but appear in the tree; tap them by label.
- **A nix dev shell's `DEVELOPER_DIR` breaks axe** (`SimulatorKit.framework does not exist`). Importing simlib
  resets it to Xcode.

## Writing a new script on the library

The library is importable in any process that a wrapper starts with the simulator skills on PYTHONPATH:

```python
from simlib import Device, FlowError, parallel, run_on_devices, simctl_launch
from record import record     # ios-sim-record
from compare import compare   # ios-sim-compare
```

| Name | Does |
|---|---|
| `Device(udid, log)` | `elements()`, `settled_elements()`, `tap(e)`, `tap_label`, `tap_tab`, `tap_id`, `swipe`, `scroll_until(prefix or predicate)`, `row_buttons(row, screen)`, `wait_for(ready, dismiss=)`, `screenshot`, `tree()` |
| `Element` | `type label x y width height identifier container`; `container` is the nearest ancestor's accessibility id, which tells you which card drew a button |
| `run_on_devices(udids, work)` | `work(udid, log)` on all at once; exit status 1 if any raised `FlowError` |
| `parallel(work, items)` | `{item: work(item)}` at once; re-raises the first `FlowError` |
| `simctl_launch`, `reboot`, `app_container` | simctl wrappers |
| `ocr(png, whitelist)` | tesseract from PATH |

The script must run outside the sandbox. `simdrive` will not run it: its subcommand table is fixed on purpose,
because an unsandboxed command must not take a script path as an argument. Give the project its own dispatcher
with a fixed table, and a sandbox-excluded wrapper in home-manager that sets the same PYTHONPATH and PATH as
`~/bin/simdrive`.
