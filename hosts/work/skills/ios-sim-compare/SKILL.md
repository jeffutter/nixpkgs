---
name: ios-sim-compare
description: 'Composite simulator recordings side by side with `simdrive compare`, aligned on wall-clock time, with pixels that changed in the last half second tinted blue and optional timed boxes and labels drawn on each panel. Use to show two builds, two configurations or two devices reacting to the same thing, after recording with ios-sim-record.'
---

# ios-sim-compare

```bash
simdrive compare --out ~/Documents/sim-runs/my-run --udid A --udid B \
  --title "A polling" --title "B subscriptions" [--overlays overlays.json] [--output side.mp4]
```

Run it bare (see `ios-sim-drive`). Input is the directory `ios-sim-record` wrote. Panels go left to right in
`--udid` order, each 1280 px tall, with the title bottom left and the elapsed time bottom right. `--output`
defaults to `<out>/compare.mp4`.

## What the picture shows

- **Blue tint:** pixels that changed since the previous frame, grown a little and held about half a second. A cell
  that updates flashes blue, so you can see which side updated first.
- **The same output time is the same wall-clock instant on every panel.** Each input is shifted by its start offset
  and frames are repeated to fill gaps (simctl writes frames only on change).

## Overlays

A JSON list. Each item draws one box on one panel for a time range:

```json
[{"udid": "A", "start": 1765487001.2, "end": 1765487004.9, "frame": [24, 410, 120, 44],
  "color": "red", "thickness": 5, "label": "B shows -110"}]
```

- `start`/`end` are epoch seconds (the same clock as `starts.json`), not video time.
- `frame` is `[x, y, w, h]` in simulator points, as `simdrive dump` and `Element` report them.
- `label` draws above the box only when the box is at least 100 points wide, so narrow cells don't cover their
  neighbours.

To make overlays, sample the screen during recording (`record(..., during=...)`) and turn intervals of interest into
items, for example red for cells that differ between two apps.

## In a script

```python
from compare import compare
compare(out_dir, [a, b], ["A", "B"], os.path.join(out_dir, "compare.mp4"), overlays)
```

The `simdrive` wrapper puts ffmpeg on PATH. Fonts are loaded by file
(`/System/Library/Fonts/Supplemental/Arial.ttf`), because nix ffmpeg has no fontconfig setup.
