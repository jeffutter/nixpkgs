"""Record several simulators at once, started together, with each recording's wall-clock start."""

import argparse
import json
import os
import signal
import subprocess
import sys
import threading
import time

from simlib import Device, FlowError


def record(udids: list[str], seconds: float, out_dir: str, during=None) -> dict[str, float]:
    """Record every simulator for `seconds`; write <udid>.mp4, starts.json and screens.json to `out_dir`.

    starts.json maps each UDID to the epoch time its recording started. screens.json maps each UDID to its screen
    size in points, which overlay frames use. `during(until)`, if given, runs while recording and must return by
    the epoch time `until`. Returns the starts.
    """
    os.makedirs(out_dir, exist_ok=True)
    screens = {}
    for udid in udids:
        device = Device(udid, lambda _: None)
        try:
            device.tree()
        except FlowError:
            pass  # the default size stands; overlays are the only thing that uses it
        screens[udid] = [device.width, device.height]
    recorders = {}
    for udid in udids:
        path = os.path.join(out_dir, f"{udid}.mp4")
        # Own process group: xcrun can run simctl as a child, and SIGINT to xcrun alone leaves it recording.
        recorders[udid] = subprocess.Popen(
            ["xcrun", "simctl", "io", udid, "recordVideo", "--codec=h264", "--force", path],
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, start_new_session=True,
        )
    starts: dict[str, float] = {}

    def await_start(udid: str, process: subprocess.Popen) -> None:
        assert process.stdout is not None
        for line in process.stdout:
            if "Recording started" in line:
                starts[udid] = time.time()
                return

    # One reader per recorder, so each start is stamped when its own line arrives.
    readers = [threading.Thread(target=await_start, args=item) for item in recorders.items()]
    for reader in readers:
        reader.start()
    for reader in readers:
        reader.join(timeout=15)
    missing = [udid for udid in udids if udid not in starts]
    if missing:
        for process in recorders.values():
            os.killpg(process.pid, signal.SIGINT)
        raise FlowError(f"recording did not start on {', '.join(missing)}")
    print(f"recording {len(udids)} simulators for {seconds:g}s "
          f"(start skew {max(starts.values()) - min(starts.values()):.3f}s)", flush=True)
    until = time.time() + seconds
    if during:
        during(until)
    time.sleep(max(0.0, until - time.time()))
    for process in recorders.values():
        os.killpg(process.pid, signal.SIGINT)
    for udid, process in recorders.items():
        process.wait()
        path = os.path.join(out_dir, f"{udid}.mp4")
        # CoreSimulator finishes the file after simctl exits: it writes <name>.sb-* and renames it into place.
        # Moving the directory before then leaves an empty .mp4 and a temp file with no index.
        deadline = time.monotonic() + 60
        while time.monotonic() < deadline and (
                not os.path.exists(path) or os.path.getsize(path) == 0
                or any(n.startswith(f"{udid}.mp4.sb-") for n in os.listdir(out_dir))):
            time.sleep(0.5)
        print(path)
    with open(os.path.join(out_dir, "starts.json"), "w") as f:
        json.dump(starts, f, indent=2)
    with open(os.path.join(out_dir, "screens.json"), "w") as f:
        json.dump(screens, f, indent=2)
    return starts


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--udid", action="append", required=True)
    parser.add_argument("--seconds", type=float, required=True)
    parser.add_argument("--out", required=True, help="directory for <udid>.mp4, starts.json and screens.json")
    args = parser.parse_args()
    try:
        record(args.udid, args.seconds, os.path.expanduser(args.out))
    except FlowError as error:
        sys.exit(f"record: {error}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
