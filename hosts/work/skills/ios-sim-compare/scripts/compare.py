"""Side-by-side video of simulator recordings, aligned on wall-clock time, with recent changes tinted blue.

Reads the directory that ios-sim-record wrote (<udid>.mp4, starts.json, screens.json). Optional overlays draw
boxes and labels on a panel for a time range.
"""

import argparse
import json
import os
import subprocess
import sys

FONT = "/System/Library/Fonts/Supplemental/Arial.ttf"  # nix ffmpeg has no fontconfig setup to find fonts by name
PANEL_HEIGHT = 1280


def _escape(text: str) -> str:
    return text.replace("\\", "\\\\").replace("'", "’").replace(":", "\\:").replace("%", "\\%")


def compare(out_dir: str, udids: list[str], titles: list[str], output: str,
            overlays: list[dict] | None = None) -> int:
    """Write `output`, one panel per UDID left to right. Returns ffmpeg's exit status.

    Each overlay is {udid, start, end, frame: [x, y, w, h], color?, thickness?, label?}: start and end are epoch
    seconds, frame is in simulator points. A label draws above the box when the box is at least 100 points wide.
    """
    with open(os.path.join(out_dir, "starts.json")) as f:
        starts = json.load(f)
    screens_path = os.path.join(out_dir, "screens.json")
    screens = json.load(open(screens_path)) if os.path.exists(screens_path) else {}
    earliest = min(starts[u] for u in udids)
    inputs, graph, panels = [], [], []
    for i, (udid, title) in enumerate(zip(udids, titles)):
        points_w, points_h = screens.get(udid, [402.0, 874.0])
        height = PANEL_HEIGHT
        width = int(round(height * points_w / points_h / 2)) * 2
        sx, sy = width / points_w, height / points_h
        boxes = []
        for overlay in overlays or []:
            if overlay["udid"] != udid:
                continue
            x, y, w, h = overlay["frame"]
            x, y, w, h = x * sx, y * sy, w * sx, h * sy
            enable = f"enable='between(t,{overlay['start'] - earliest:.2f},{overlay['end'] - earliest:.2f})'"
            color = overlay.get("color", "red")
            boxes.append(f"drawbox=x={x:.0f}:y={y:.0f}:w={w:.0f}:h={h:.0f}:color={color}"
                         f":t={overlay.get('thickness', 5)}:{enable}")
            if overlay.get("label") and overlay["frame"][2] >= 100:
                boxes.append(f"drawtext=fontfile={FONT}:text='{_escape(overlay['label'])}':x={x + 4:.0f}"
                             f":y={max(0, y - 26):.0f}:fontsize=22:fontcolor=white:box=1:boxcolor={color}@0.85"
                             f":boxborderw=4:{enable}")
        inputs += ["-i", os.path.join(out_dir, f"{udid}.mp4")]
        # simctl writes a frame only when the screen changes. Shift each recording by its start offset so the
        # same output time is the same wall-clock instant, then let fps repeat frames to fill the gaps.
        offset = starts[udid] - earliest
        graph += [
            f"[{i}:v]setpts=PTS-STARTPTS+{offset:.3f}/TB,fps=30:start_time=0,"
            f"scale={width}:{height},setsar=1,format=rgba,split[v{i}][d{i}]",
            # Mask of pixels that changed since the previous frame, grown and held about half a second.
            f"[d{i}]tblend=all_mode=difference,format=gray,lut=c0='if(gt(val,18),255,0)',"
            f"dilation,dilation,dilation,tmix=frames=15,lut=c0='val*0.6'[m{i}]",
            f"color=c=0x3399ff:s={width}x{height}:r=30,format=rgba[r{i}]",
            f"[r{i}][m{i}]alphamerge[t{i}]",
            f"[v{i}][t{i}]overlay=shortest=1,"
            + "".join(f"{box}," for box in boxes) +
            f"drawtext=fontfile={FONT}:text='{_escape(title)}':x=16:y=h-56:fontsize=34:fontcolor=white:box=1"
            f":boxcolor=black@0.6:boxborderw=8,"
            f"drawtext=fontfile={FONT}:text='%{{pts\\:hms}}':x=w-tw-16:y=h-56:fontsize=34:fontcolor=white:box=1"
            f":boxcolor=black@0.6:boxborderw=8[p{i}]",
        ]
        panels.append(f"[p{i}]")
    if len(panels) == 1:
        graph.append(f"{panels[0]}null[out]")
    else:
        graph.append("".join(panels) + f"hstack=inputs={len(panels)}:shortest=1[out]")
    command = ["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", *inputs,
               "-filter_complex", ";".join(graph), "-map", "[out]", "-c:v", "libx264", "-pix_fmt", "yuv420p",
               "-shortest", output]
    result = subprocess.run(command)
    if result.returncode == 0:
        print(output)
    return result.returncode


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", required=True, help="the directory ios-sim-record wrote")
    parser.add_argument("--udid", action="append", required=True, help="panel order, left to right")
    parser.add_argument("--title", action="append", help="one per --udid; defaults to the UDID prefix")
    parser.add_argument("--output", help="the .mp4 to write; defaults to <out>/compare.mp4")
    parser.add_argument("--overlays", help="JSON file: a list of overlays (see compare() in this script)")
    args = parser.parse_args()
    out_dir = os.path.expanduser(args.out)
    titles = args.title or [udid[:8] for udid in args.udid]
    if len(titles) != len(args.udid):
        sys.exit("compare: give one --title per --udid")
    overlays = json.load(open(args.overlays)) if args.overlays else None
    return compare(out_dir, args.udid, titles, args.output or os.path.join(out_dir, "compare.mp4"), overlays)


if __name__ == "__main__":
    sys.exit(main())
