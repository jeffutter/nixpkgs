---
name: ios-sim-record
description: 'Screen-record several iOS simulators at the same moment with `simdrive record`, keeping each recording''s wall-clock start (starts.json) and screen size (screens.json) so the videos can be aligned and annotated later. Use when you need simultaneous simulator recordings to compare, or a recording to line up with logs or network captures.'
---

# ios-sim-record

```bash
simdrive record --udid A --udid B --seconds 60 --out ~/Documents/sim-runs/my-run
```

Run it bare (see `ios-sim-drive`). It writes to `--out`:

| File | Holds |
|---|---|
| `<udid>.mp4` | H.264 recording |
| `starts.json` | `{udid: epoch seconds}` when each recording started; start skew is printed (usually a few ms) |
| `screens.json` | `{udid: [width, height]}` in points, for overlay frames |

Make side-by-side video with `ios-sim-compare`.

## Facts that matter when you use the videos

- **simctl writes a frame only when the screen changes.** The files are variable frame rate, so a frame's
  timestamp is when the screen changed: `ffprobe -v error -select_streams v -show_entries frame=pts_time -of csv=p=0
  <udid>.mp4`. Align recordings with `setpts` offsets from `starts.json`, never with `-ss`.
- **Wall-clock time of a frame** = `starts[udid] + pts - first_pts`. Use it to match frames to log lines or network
  events that carry epoch times.
- Stop is SIGINT to each `simctl io recordVideo`; a killed run leaves an unplayable file.

## In a script

```python
from record import record
starts = record([a, b], seconds, out_dir, during=lambda until: sample_until(until))
```

`during(until)` runs while recording and must return by the epoch time `until`. Use it to sample the screen in
step with the video. See `ios-sim-drive` for how a script gets the module on its path.
