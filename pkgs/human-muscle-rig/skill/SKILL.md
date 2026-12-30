---
name: exercise-figure
description: Draw exercise poses as images and exercises in motion as short videos (MP4, WebM, GIF) on an anatomical muscle figure with the `muscle-rig` CLI, including new exercises written from a description. Use when asked for a picture, animation or clip of an exercise, stretch or body position, or of the muscles one works.
---

# Exercise figure

`muscle-rig --help` has every option. Always look at the result before you hand it over.

## 1. Look for it first

Run `muscle-rig list`. If the exercise is there, draw it:

```sh
muscle-rig image squat_bottom -o squat.png
muscle-rig image pull_up --at 2 -v back -o pull-up.png   # one moment of a clip
muscle-rig video squat -v left -o squat.mp4
```

Pick the view that shows the movement: `left` for bends at hip, knee or elbow, `front` for arms or legs moving sideways, `back` for the back muscles.

## 2. Otherwise write a motion file

Start from a copy of `@skill@/examples.json`: a lateral raise (arms only) and a hip hinge (feet held on the floor). Draw it with `-f FILE`.

- Give each pose a `base` from the list, the nearest one, and only the joints that differ. Joints not named keep the base's angles.
- Write each side by its own name (`forearm_r` and `forearm_l`). A joint you name replaces all of that joint's angles from the base. The unsided name (`forearm`) adds to them instead.
- A clip's `keys` name poses at times in seconds, the first at 0. For `"loop": true`, end on the pose it began with. Repeat a pose in two keys to pause. Allow 1-2 s for each direction.
- `use` colours the working muscles from 0 to 1: `drives`, `assists`, `holds`. Stretched muscles colour themselves.
- Feet that stay put: hold `heel` and `ball` on `{"prop": "floor"}` with `"reach": ["thigh"]`. The legs then bend to meet the floor. Hands on the floor: hold `flat_palm`.
- Lean the whole body with `root` `flexion` (positive is forward, about 72 for a plank). To hinge at the hip, give `root` and `thigh` similar flexion.

Angles are in degrees, 0 is standing with palms forward, and the main ranges are:

| Joint | Rotations |
|---|---|
| `upper_arm` | `flexion` -130 to 180 (forward and up), `abduction` -40 to 170 (sideways), `rotation` -110 to 130, `horizontal` -45 to 90 |
| `forearm` | `flexion` -8 to 150 |
| `radius` | `supination` -170 to 10 (0 palm forward, -75 palm to the thigh, -150 palm back) |
| `hand` | `flexion` -115 to 90 |
| `thigh` | `flexion` -55 to 150, `abduction` -30 to 90, `rotation` -60 to 60 |
| `shin` | `flexion` -5 to 160 |
| `foot` | `dorsiflexion` -60 to 40 |
| `spine_01` to `spine_05` | `flexion` -10 to 15 each, `side_bend`, `rotation` |
| `neck_01`, `neck_02`, `head` | `flexion` -25 to 20 each |

Equipment, holds on bars, jumps and your own anchors: `@share@/docs/integration/motion-files.md`. Joint, muscle and anchor names: `jq -r '.joints[].name'` (or `.structures[].id`, `.anchors | keys[]`) on `@share@/viewer/model/human-muscle-rig.json`.

## 3. Check it

Draw the end pose from `left` and from `front` as images and read them. Fix the angles, then make the video and read a few of its frames:

```sh
ffmpeg -v error -y -i out.mp4 -vf "fps=2,scale=300:-1,tile=4x2" -frames:v 1 frames.png
```

These go wrong without an error message:

- An angle outside its range gives a wrong pose.
- A misspelt muscle in `use` is not coloured.

## Limits

- Equipment stands still, so dumbbells, barbells and cables cannot move with the hands. Draw the movement without them and say so.
- The pictures show a plausible pose, not checked technique. Say so if the user will train from them.
- Shared pictures need the credit line at the end of `muscle-rig --help`. Tell the user.
