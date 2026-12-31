---
name: exercise-figure
description: Draw exercise poses as images and exercises in motion as short videos (MP4, WebM, GIF) on an anatomical muscle figure with the `muscle-rig` CLI, including new exercises written from a description. Use when asked for a picture, animation or clip of an exercise, stretch or body position, or of the muscles one works.
---

# Exercise figure

`muscle-rig --help` has every option. Before you draw, write down what the picture must show: which side works, what touches the floor, which joints are bent, and what must not move. Check the result against that list (step 3).

## 1. Look for it first

Run `muscle-rig list`. If the exercise is there, draw it:

```sh
muscle-rig image squat_bottom -o squat.png
muscle-rig image pull_up --at 2 -v back -o pull-up.png   # one moment of a clip
muscle-rig video squat -v left -o squat.mp4
```

Pick the view that shows the movement: `left` for bends at hip, knee or elbow, `front` for arms or legs moving sideways, `back` for the back muscles and glutes, `AZIMUTH,20` to see the floor from slightly above. Leave some view in which the working muscle can be seen.

## 2. Otherwise write a motion file

Start from a copy of `@skill@/examples.json` and draw it with `-f FILE`:

| Clip | Shows how to |
|---|---|
| `lateral_raise` | move the arms alone |
| `hip_hinge` | keep both feet on the floor |
| `side_lying_adduction` | lie on the side with one foot planted, and colour a muscle by `effort` |
| `band_abduction` | tie a band or strap to a moving ankle |

`muscle-rig show NAME` prints the angles and holds of any pose or clip, to copy from.

- Give each pose a `base`, the nearest one in the list, and only the joints that differ. Joints not named keep the base's angles.
- Write each side by its own name (`forearm_r` and `forearm_l`). A joint you name replaces all of that joint's angles from the base. The unsided name (`forearm`) adds to them instead.
- A clip's `keys` name poses at times in seconds, the first at 0. For `"loop": true`, end on the pose it began with. Repeat a pose in two keys to pause. Allow 1-2 s for each direction.
- `use` colours the working muscles from 0 to 1: `drives`, `assists`, `holds`. Name one side (`gluteus_medius_r`) for a one-sided exercise. A pose drawn by itself needs its own `use`; or draw the clip with `--at`. Stretched muscles turn blue by themselves; `--no-stretch` leaves that out.
- In an isometric hold the pose stays the same and only the colour changes: give the clip `effort`, percent at even steps (`{"gluteus_medius_r": [10, 60, 100, 100, 60, 10]}`).
- Feet that stay put: hold `heel` and `ball` on `{"prop": "floor"}` with `"reach": ["thigh"]`. The legs then bend to meet the floor. Hands on the floor: hold `flat_palm`. For one foot use `heel_r`, `ball_r` and `thigh_r`.
- Give all poses of a clip the same `hold`, that of the parts that stay put throughout. A part that lifts off is not held at all.
- Turn the whole body with `root`: `flexion` 72 for a plank, -90 on the back, `side_bend` 90 on the left side (the right side is then on top). Lying down, hold `body` on the floor.
- Set the angles of a planted foot near the real ones, as `reach` only corrects them: a bent top leg that is not held lies on the floor instead of standing on it.
- To hinge at the hip, give `root` and `thigh` similar flexion.

Angles are in degrees, 0 is standing with palms forward, and the main ranges are:

| Joint | Rotations |
|---|---|
| `upper_arm` | `flexion` -130 to 180 (forward and up), `abduction` -40 to 170 (sideways), `rotation` -110 to 130, `horizontal` -45 to 90 |
| `forearm` | `flexion` -8 to 150 |
| `radius` | `supination` -170 to 10 (0 palm forward, -75 palm to the thigh, -150 palm back) |
| `hand` | `flexion` -115 to 90 |
| `thigh` | `flexion` -55 to 150, `abduction` -30 to 90, `rotation` -60 to 60 (positive turns the knee outward; seated, negative swings the foot outward) |
| `shin` | `flexion` -5 to 160 |
| `foot` | `dorsiflexion` -60 to 40 |
| `spine_01` to `spine_05` | `flexion` -10 to 15 each, `side_bend`, `rotation` |
| `neck_01`, `neck_02`, `head` | `flexion` -25 to 20 each |

Equipment goes into `setups` as boxes, cylinders and bands, in metres, with +X to the figure's left, +Y up and +Z to its front. Boxes and cylinders stand still. A `band` is a straight strand from a fixed point to the body and follows it:

- `anchor` is one of the model's own with its side (`ankle_r`, `palm_l`). A band on an anchor of your own is not drawn.
- `at` lies on a box, a cylinder or the floor.
- It is drawn only while its span is between `length` and `longest`.

Holds on bars, jumps and the rest: `@share@/docs/integration/motion-files.md`. Joint, muscle and anchor names: `jq -r '.joints[].name'` (or `.structures[].id`, `.anchors | keys[]`) on `@share@/viewer/model/human-muscle-rig.json`.

## 3. Check it

Draw a sheet and read it:

```sh
muscle-rig sheet NAME -f moves.json -o check.png                  # front, left, back and top
muscle-rig sheet NAME -f moves.json -v -20,20 -o final-view.png   # the view you chose
```

Go through your list point by point. One view hides mistakes: a foot that seems planted from the front may lie on its side. Look at the first and last moment of a clip as well as the middle.

Fix every point that is wrong, and correct the `warning:` lines the tool prints, before you hand anything over. A known mistake is not a note for the report. Only name what the tool cannot draw.

Then make the final images and videos. If equipment is cut off, use `--zoom 0.8`.

## Limits

- Dumbbells and barbells cannot move with the hands. Draw the movement without them and say so. A cable or strap can be drawn as a band.
- There are no arrows or labels. Put them into the text beside the picture.
- The pictures show a plausible pose, not checked technique. Say so if the user will train from them.
- Shared pictures need the credit line at the end of `muscle-rig --help`. Tell the user.
