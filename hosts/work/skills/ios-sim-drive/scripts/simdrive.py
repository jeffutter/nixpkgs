"""simdrive: drive iOS simulators with axe, on every --udid at once.

Generic commands live here. These names run another skill's module in the same (sandbox-excluded) process:
  record      ios-sim-record      record simulators together
  compare     ios-sim-compare     side-by-side video of a recording
"""

import argparse
import json
import re
import runpy
import shutil
import sys

from simlib import Device, FlowError, reboot, run_on_devices, simctl_launch

# A fixed table, not a path argument: simdrive runs outside the sandbox. The wrapper puts the modules on PYTHONPATH.
EXTENSIONS = {
    "record": "ios-sim-record",
    "compare": "ios-sim-compare",
}


def dump(device: Device, raw: str | None) -> None:
    if not raw:
        for e in sorted(device.elements(), key=lambda e: (e.y, e.x)):
            device.log(f"{e.type:12} {e.x:4.0f} {e.y:4.0f} {e.width:4.0f} {e.height:4.0f} {e.label[:70]}"
                       f"  {e.identifier}")
        return
    stack = [(node, ()) for node in device.tree()]
    while stack:
        node, path = stack.pop()
        step = f"{node.get('type')}[{node.get('AXUniqueId') or node.get('AXLabel') or ''}]"[:60]
        stack.extend((child, (*path, step)) for child in reversed(node.get("children") or []))
        if re.search(raw, node.get("AXLabel") or ""):
            device.log(" > ".join((*path, step)))
            device.log("  node: " + json.dumps({k: v for k, v in node.items() if k != "children"}))
            inner = [node]
            while inner:
                child = inner.pop()
                for grandchild in child.get("children") or []:
                    device.log(f"  child: {grandchild.get('type')} {grandchild.get('AXLabel')!r} "
                               f"value={grandchild.get('AXValue')!r} id={grandchild.get('AXUniqueId')!r}")
                    inner.append(grandchild)


def main() -> int:
    if len(sys.argv) > 1 and sys.argv[1] in EXTENSIONS:
        name = sys.argv[1]
        sys.argv = [f"simdrive {name}", *sys.argv[2:]]
        runpy.run_module(name, run_name="__main__")
        return 0

    parser = argparse.ArgumentParser(prog="simdrive", description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True, metavar="command")
    for name, skill in EXTENSIONS.items():
        commands.add_parser(name, help=f"see {skill}", add_help=False)

    dump_parser = commands.add_parser("dump", help="print labelled on-screen elements: type x y w h label id")
    dump_parser.add_argument("--udid", action="append", required=True)
    dump_parser.add_argument("--raw", metavar="REGEX", help="print every attribute of nodes whose label matches")

    tap_parser = commands.add_parser("tap", help="tap one element by label, tab label or accessibility id")
    tap_parser.add_argument("--udid", action="append", required=True)
    target = tap_parser.add_mutually_exclusive_group(required=True)
    target.add_argument("--label")
    target.add_argument("--tab", help="a tab bar item; skips back buttons with the same label")
    target.add_argument("--id", help="accessibility identifier")

    scroll_parser = commands.add_parser("scroll-to", help="scroll until an element with this label prefix is "
                                                          "in the middle of the screen")
    scroll_parser.add_argument("--udid", action="append", required=True)
    scroll_parser.add_argument("--label", required=True, help="label prefix")
    scroll_parser.add_argument("--tap", action="store_true", help="tap it once found")
    scroll_parser.add_argument("--max-swipes", type=int, default=25)

    swipe_parser = commands.add_parser("swipe", help="drag the content up by a fraction of the screen")
    swipe_parser.add_argument("--udid", action="append", required=True)
    swipe_parser.add_argument("--fraction", type=float, default=0.35, help="negative drags down")
    swipe_parser.add_argument("--duration", type=float, default=0.4)

    launch_parser = commands.add_parser("launch", help="relaunch an app with launch arguments and environment")
    launch_parser.add_argument("--udid", action="append", required=True)
    launch_parser.add_argument("--bundle", required=True)
    launch_parser.add_argument("--env", action="append", default=[], metavar="KEY=VALUE")
    launch_parser.add_argument("--wait-for", action="append", default=[], metavar="LABEL",
                               help="return once every one of these labels is on screen")
    launch_parser.add_argument("--dismiss", action="append", default=[], metavar="LABEL",
                               help="tap this label whenever it appears while waiting (first-run prompts)")
    launch_parser.add_argument("args", nargs="*", help="launch arguments, after --")

    reboot_parser = commands.add_parser("reboot", help="shut down and boot (fixes a tab bar that ignores taps)")
    reboot_parser.add_argument("--udid", action="append", required=True)

    args = parser.parse_args()
    if shutil.which("axe") is None:
        sys.exit("simdrive: axe is not on PATH (brew install cameroncooke/axe/axe)")

    if args.command == "dump":
        return run_on_devices(args.udid, lambda udid, log: dump(Device(udid, log), args.raw))
    if args.command == "tap":
        def tap(udid: str, log) -> None:
            device = Device(udid, log)
            if args.tab:
                device.tap_tab(args.tab)
            elif args.id:
                device.tap_id(args.id)
            else:
                device.tap_label(args.label)
        return run_on_devices(args.udid, tap)
    if args.command == "scroll-to":
        def scroll(udid: str, log) -> None:
            device = Device(udid, log)
            element, _ = device.scroll_until(args.label, max_swipes=args.max_swipes)
            if args.tap:
                device.tap(element)
        return run_on_devices(args.udid, scroll)
    if args.command == "swipe":
        return run_on_devices(args.udid, lambda udid, log: Device(udid, log).swipe(args.fraction, args.duration))
    if args.command == "launch":
        env = dict(item.split("=", 1) for item in args.env)

        def launch(udid: str, log) -> None:
            simctl_launch(udid, args.bundle, args.args, env)
            log(f"launched {args.bundle}")
            if args.wait_for:
                Device(udid, log).wait_for(lambda labels: all(w in labels for w in args.wait_for),
                                           dismiss=args.dismiss)
                log("ready")
        return run_on_devices(args.udid, launch)
    if args.command == "reboot":
        def restart(udid: str, log) -> None:
            reboot(udid)
            log("booted")
        return run_on_devices(args.udid, restart)
    return 2


if __name__ == "__main__":
    try:
        sys.exit(main())
    except FlowError as error:
        sys.exit(f"simdrive: {error}")
