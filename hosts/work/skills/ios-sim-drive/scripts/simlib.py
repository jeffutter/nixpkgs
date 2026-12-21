"""Drive iOS simulators through axe: read the accessibility tree, tap, swipe, scroll to an element, launch.

Other scripts import this module; the simdrive wrapper puts it on PYTHONPATH. See SKILL.md.
"""

import json
import os
import re
import shutil
import subprocess
import threading
import time
from dataclasses import dataclass

# A nix dev shell points DEVELOPER_DIR at an SDK stub without SimulatorKit, which axe and simctl need.
if os.environ.get("DEVELOPER_DIR", "").startswith("/nix/store/"):
    os.environ["DEVELOPER_DIR"] = "/Applications/Xcode.app/Contents/Developer"
    os.environ.pop("SDKROOT", None)


class FlowError(Exception):
    pass


@dataclass
class Element:
    type: str
    label: str
    x: float
    y: float
    width: float
    height: float
    identifier: str = ""
    container: str = ""  # the nearest ancestor's accessibility identifier, e.g. the card that draws this button
    enabled: bool = True

    @property
    def center(self) -> tuple[float, float]:
        return self.x + self.width / 2, self.y + self.height / 2


class Device:
    """One simulator, driven through axe. Every method blocks until axe returns."""

    def __init__(self, udid: str, log=print):
        self.udid = udid
        self.log = log
        self.width, self.height = 402.0, 874.0

    def axe(self, *args: str) -> str:
        result = subprocess.run(["axe", *args, "--udid", self.udid], capture_output=True, text=True)
        if result.returncode != 0:
            raise FlowError(f"axe {args[0]} failed: {result.stderr.strip().splitlines()[-1:]}")
        return result.stdout

    def tree(self) -> list[dict]:
        tree = json.loads(self.axe("describe-ui"))
        if tree and tree[0].get("frame"):
            self.width, self.height = tree[0]["frame"]["width"], tree[0]["frame"]["height"]
        return tree

    def elements(self) -> list[Element]:
        """Labelled elements whose centre is on screen, from the full accessibility tree."""
        found = []
        stack = [(node, "") for node in self.tree()]
        while stack:
            node, container = stack.pop()
            identifier = node.get("AXUniqueId") or ""
            stack.extend((child, identifier or container) for child in node.get("children") or [])
            label, frame = node.get("AXLabel"), node.get("frame")
            if not label or not frame or node.get("type") == "Slider":
                continue
            element = Element(node.get("type", ""), label, frame["x"], frame["y"], frame["width"], frame["height"],
                              identifier, container, node.get("enabled", True) is not False)
            cx, cy = element.center
            if 0 <= cx <= self.width and 0 <= cy <= self.height:
                found.append(element)
        return found

    def tap(self, element: Element) -> None:
        x, y = element.center
        self.axe("tap", "-x", f"{x:.0f}", "-y", f"{y:.0f}")
        self.log(f"tap {element.label!r}")

    def tap_label(self, label: str, attempts: int = 4) -> None:
        for attempt in range(attempts):
            try:
                self.axe("tap", f"--label={label}")
                self.log(f"tap {label!r}")
                return
            except FlowError:
                if attempt == attempts - 1:
                    raise
                time.sleep(0.5)

    def tap_id(self, identifier: str) -> None:
        element = next((e for e in self.elements() if e.identifier == identifier), None)
        if element is None:
            raise FlowError(f"no element with identifier {identifier!r} on screen")
        self.tap(element)

    def tap_tab(self, label: str) -> None:
        """Tap a tab bar item; a back button can carry the same label as the tab it returns to."""
        tab = next((e for e in self.elements() if e.type == "RadioButton" and e.label == label), None)
        if tab is None:
            raise FlowError(f"no {label!r} tab on screen")
        self.tap(tab)

    def swipe(self, fraction: float, duration: float = 0.4) -> None:
        """Drag content up by `fraction` of the screen height; negative drags it down.

        A short duration flings the list on with momentum; a long one moves it by about the dragged distance.
        """
        x, mid = self.width / 2, self.height * 0.55
        start, end = mid + self.height * fraction / 2, mid - self.height * fraction / 2
        self.axe("swipe", "--start-x", f"{x:.0f}", "--start-y", f"{start:.0f}",
                 "--end-x", f"{x:.0f}", "--end-y", f"{end:.0f}", "--duration", f"{duration}")

    def screenshot(self, path: str) -> None:
        self.axe("screenshot", "--output", path)

    def settled_elements(self, timeout: float = 4.0) -> list[Element]:
        """Read the screen until two reads in a row agree, so scroll momentum has stopped."""
        deadline = time.monotonic() + timeout

        def positions(screen: list[Element]) -> list[tuple[float, float]]:
            return [(e.x, e.y) for e in screen]  # labels can change on their own; positions only move on scroll

        previous = self.elements()
        while time.monotonic() < deadline:
            current = self.elements()
            if positions(current) == positions(previous):
                return current
            previous = current
        return previous

    def scroll_until(self, match, max_swipes: int = 25, band: tuple[float, float] = (0.3, 0.75)
                     ) -> tuple[Element, list[Element]]:
        """Scroll until an element rests inside `band` (fractions of the screen height).

        `match` is a label prefix, or a predicate over elements whose docstring names the target in errors.
        Reverses at the end of the list. Returns the element and the settled screen it was found on, so callers
        read positions from one snapshot.
        """
        label_prefix = match if isinstance(match, str) else getattr(match, "__doc__", None) or "the target"
        matches_element = (lambda e: e.label.startswith(match)) if isinstance(match, str) else match
        top, bottom = self.height * band[0], self.height * band[1]
        last_y = None
        direction, previous_labels = 1, None
        for swipe in range(max_swipes + 1):
            screen = self.settled_elements()
            matches = [e for e in screen if matches_element(e)]
            labels = [(e.label, round(e.y)) for e in screen]
            if not matches and labels == previous_labels:
                direction = -direction
                self.log("reached the end of the list; scrolling the other way")
            previous_labels = labels
            if matches:
                # A row's own button is short; a labelled container can span a whole card.
                element = min(matches, key=lambda e: (e.type != "Button", e.height))
                cy = element.center[1]
                if top <= cy <= bottom:
                    self.log(f"found {element.label!r} after {swipe} swipes")
                    return element, screen
                if last_y is not None and abs(cy - last_y) < 2:
                    self.log(f"found {element.label!r} at y={cy:.0f}, the closest the list scrolls")
                    return element, screen
                last_y = cy
                self.log(f"{element.label!r} at y={cy:.0f}, outside {top:.0f}-{bottom:.0f}; re-centring")
                self.swipe((cy - self.height * 0.5) / self.height, duration=1.5)
                continue
            self.swipe(0.35 * direction)
        raise FlowError(f"no element starting with {label_prefix!r} after {max_swipes} swipes")

    @staticmethod
    def row_buttons(row: Element, screen: list[Element]) -> list[Element]:
        """Buttons to the right of `row` whose vertical centre falls inside it, left to right."""
        top, bottom = row.y, row.y + row.height
        return sorted(
            (e for e in screen
             if e.type == "Button" and e.x > row.x + row.width - 1 and top <= e.center[1] <= bottom),
            key=lambda e: e.x,
        )

    def wait_for(self, ready, timeout: float = 45, dismiss: list[str] = ()) -> None:
        """Poll until `ready(labels)` is true, tapping any label in `dismiss` (first-run prompts) on the way."""
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            labels = {e.label for e in self.elements()}
            prompt = next((label for label in dismiss if label in labels), None)
            if prompt:
                self.tap_label(prompt)
            elif ready(labels):
                return
            time.sleep(1)
        raise FlowError(f"screen not ready within {timeout:g} s")


def simctl_launch(udid: str, bundle: str, args: list[str] = (), env: dict[str, str] | None = None) -> None:
    """Relaunch `bundle`. `env` reaches the app's environment (simctl passes SIMCTL_CHILD_* through)."""
    child_env = {**os.environ, **{f"SIMCTL_CHILD_{k}": v for k, v in (env or {}).items()}}
    result = subprocess.run(["xcrun", "simctl", "launch", "--terminate-running-process", udid, bundle, *args],
                            capture_output=True, text=True, env=child_env)
    if result.returncode != 0:
        raise FlowError(f"simctl launch failed: {result.stderr.strip()}")


def reboot(udid: str) -> None:
    """Shut down and boot one simulator, waiting until it has finished booting."""
    subprocess.run(["xcrun", "simctl", "shutdown", udid], capture_output=True, text=True)
    for command in (["xcrun", "simctl", "boot", udid], ["xcrun", "simctl", "bootstatus", udid, "-b"]):
        result = subprocess.run(command, capture_output=True, text=True)
        if result.returncode != 0:
            raise FlowError(f"{' '.join(command[1:3])} failed: {result.stderr.strip()}")


def app_container(udid: str, bundle: str) -> str | None:
    result = subprocess.run(["xcrun", "simctl", "get_app_container", udid, bundle, "data"],
                            capture_output=True, text=True)
    return result.stdout.strip() if result.returncode == 0 else None


def parallel(work, items) -> dict:
    """Run work(item) for every item at once; return {item: result}. Re-raises the first FlowError."""
    results, errors = {}, []

    def run(item):
        try:
            results[item] = work(item)
        except FlowError as error:
            errors.append(error)

    threads = [threading.Thread(target=run, args=(item,)) for item in items]
    for thread in threads:
        thread.start()
    for thread in threads:
        thread.join()
    if errors:
        raise errors[0]
    return results


def run_on_devices(udids: list[str], work) -> int:
    """Run work(udid, log) on every simulator at once, log lines prefixed when there is more than one."""
    lock = threading.Lock()
    failures = []

    def worker(udid: str) -> None:
        def log(message: str) -> None:
            with lock:
                print(f"[{udid[:8]}] {message}" if len(udids) > 1 else message, flush=True)

        try:
            work(udid, log)
        except FlowError as error:
            log(f"failed: {error}")
            failures.append(udid)

    threads = [threading.Thread(target=worker, args=(udid,)) for udid in udids]
    for thread in threads:
        thread.start()
    for thread in threads:
        thread.join()
    return 1 if failures else 0


def ocr(png: bytes, whitelist: str = "", psm: int = 7) -> str:
    """Text in a PNG via tesseract from PATH. psm 7 reads one line."""
    tesseract = shutil.which("tesseract")
    if tesseract is None:
        raise FlowError("tesseract is not on PATH")
    command = [tesseract, "stdin", "stdout", "--psm", str(psm)]
    if whitelist:
        command += ["-c", f"tessedit_char_whitelist={whitelist}"]
    return subprocess.run(command, input=png, capture_output=True).stdout.decode()


def slug(text: str) -> str:
    return re.sub(r"[^A-Za-z0-9]+", "-", text).strip("-")
