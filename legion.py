#!/usr/bin/env python3
"""Y34wz-30 static lighting over Linux hidraw.
The encoder follows OpenDisplay-Lenovo's LenovoStripPalette (GPL-3.0-or-later).
Discovery and dry runs never open a device for writing.
"""
import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import struct
import tempfile
import tomllib

STATE = Path(os.getenv("XDG_STATE_HOME") or Path.home() / ".local/state")
STORE = STATE / "omarchy-legion/state.json"
THEME = STATE / "omarchy/current/theme/colors.toml"
# Exact descriptor for the observed USB feature 0x72, page FF00, 167 bytes.
DESCRIPTOR = "a0291796f71618651662c9a52fe5a81586053d2251de95268fd27485055bdcea"


def frame(colors, brightness):
    if type(brightness) is not int or not 0 <= brightness <= 100:
        raise ValueError("brightness")
    if not isinstance(colors, list) or len(colors) not in (1, 6) or not all(
        isinstance(c, str) and re.fullmatch("#?[a-fA-F0-9]{6}", c) for c in colors
    ):
        raise ValueError("colors")
    report = bytearray(168)
    report[:22] = bytes.fromhex("7201ff0000006400ff00800001ff0000000000ff0080")
    report[17] = brightness
    report[95:140] = b"".join(bytes.fromhex(c.removeprefix("#")) * n
                             for c, n in zip(colors * 6, (3, 2, 3, 2, 3, 2)))
    return report


def displays(sys=Path("/sys")):
    matches = []
    for edid in (sys / "class/drm").glob("*/edid"):
        if (edid.parent / "status").read_text().strip() != "connected":
            continue
        data = edid.read_bytes()[:128]
        if (len(data) == 128 and sum(data) % 256 == 0 and
                data[:12] == bytes.fromhex("00ffffffffffff0030aeb067")):
            matches.append(edid.parent)
    return matches


def discover(sys=Path("/sys"), dev=Path("/dev")):
    connected = displays(sys)
    if len(connected) != 1:
        return ("ambiguous" if connected else "absent"), None
    devices = [p for p in (sys / "class/hidraw").glob("hidraw*")
               if "HID_ID=0003:000017EF:000010AC" in (p / "device/uevent").read_text().splitlines()]
    if len(devices) != 1:
        return ("ambiguous" if devices else "usb"), None
    hid = devices[0]
    if hashlib.sha256((hid / "device/report_descriptor").read_bytes()).hexdigest() != DESCRIPTOR:
        return "unsupported", None
    node = dev / hid.name
    return ("ready" if os.access(node, os.R_OK | os.W_OK) else "permission"), node


def matches(handle):
    # INVARIANT: check the open handle in case USB hotplug reused a hidraw number.
    info = fcntl.ioctl(handle, 0x80084803, bytes(8))
    if struct.unpack("=IHH", info) != (3, 0x17ef, 0x10ac):
        return False
    # HIDIOCGRDESCSIZE returns the payload length. The 4100-byte ioctl struct
    # is a capacity only. Linux rejects a requested payload size of 4096.
    size, = struct.unpack("=I", fcntl.ioctl(handle, 0x80044801, bytes(4)))
    if not 0 < size < 4096:
        return False
    desc = bytearray(4100)
    struct.pack_into("=I", desc, 0, size)
    fcntl.ioctl(handle, 0x90044802, desc)
    return hashlib.sha256(desc[4:4+size]).hexdigest() == DESCRIPTOR


def device_status():
    result, node = discover()
    if result != "ready":
        return result
    with node.open("rb", buffering=0) as handle:
        return "ready" if matches(handle) else "unsupported"


def send(report):
    result, node = discover()
    if result != "ready":
        return result
    with node.open("r+b", buffering=0) as handle:
        if not matches(handle) or discover() != ("ready", node):
            return "unsupported"
        # Linux HIDIOCSFEATURE(168), including the report ID.
        if fcntl.ioctl(handle, 0xc0a84806, report) != len(report):
            return "error"
    return "sent"


def theme():
    try:
        with THEME.open("rb") as src:
            palette = tomllib.load(src)
        names = ["red", "yellow", "green", "cyan", "blue", "magenta"]
        colors = [palette.get(k, palette.get(f"color{i}")) for k, i in zip(names, [1,3,2,6,4,5])]
        frame(colors, 0)
        return ["#" + c.lstrip("#") for c in colors]
    except (OSError, ValueError):
        return []


def palette_name(value):
    if not isinstance(value, str):
        raise ValueError("name")
    name = value.strip()
    if not 1 <= len(name) <= 24 or not name.isprintable() or set("<>") & set(name):
        raise ValueError("name")
    return name


def selection(colors, level, sync=False):
    frame(colors, level)
    return dict(colors=["#" + c.lstrip("#").lower() for c in
                        (colors * 6 if len(colors) == 1 else colors)],
                level=level, sync=sync)


def read_state():
    result = {"library": []}
    try:
        data = json.loads(STORE.read_text())
    except FileNotFoundError:
        return result
    if not isinstance(data, dict):
        raise ValueError("state")
    if "last" in data:
        item = data["last"]
        if not isinstance(item, dict):
            raise ValueError("last")
        result["last"] = selection(item.get("colors"), item.get("level"), item.get("sync") is True)
    library = data.get("library", [])
    # The original single favorite migrates on the next explicit save or edit.
    if "library" not in data and isinstance(data.get("saved"), dict):
        library = [dict(data["saved"], name="Favorite")]
    if not isinstance(library, list) or len(library) > 32:
        raise ValueError("library")
    for item in library:
        if not isinstance(item, dict):
            raise ValueError("palette")
        entry = selection(item.get("colors"), item.get("level"))
        result["library"].append(dict(entry, name=palette_name(item.get("name"))))
    return result


def execute(action, colors, level, name="Favorite"):
    if action == "status":
        return dict(status=device_status(), theme=theme(), **read_state())
    if action == "dry-run":
        return dict(report=frame(colors, level).hex())
    STORE.parent.mkdir(parents=True, exist_ok=True)
    with (STORE.parent / "lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        state = read_state()
        last = state.get("last", {})
        if action == "refresh":
            if not last.get("sync") or last["colors"] == theme():
                return dict(status="idle")
            level = last["level"]
        sync = action in ("theme", "refresh")
        if sync:
            colors = theme()
            if not colors:
                return dict(status="noTheme")
        if action in ("save", "delete"):
            name = palette_name(name)
            library = [entry for entry in state["library"] if entry["name"] != name]
            if action == "save":
                if len(library) >= 32:
                    return dict(status="full")
                library.insert(0, dict(selection(colors, level), name=name))
            state["library"] = library
            status = "saved"
        else:
            status = send(frame(colors, level))
            if status != "sent":
                return dict(status=status)
            state["last"] = selection(colors, level, sync)
        with tempfile.NamedTemporaryFile(dir=STORE.parent, mode="w", delete=False) as tmp:
            json.dump(state, tmp)
        os.replace(tmp.name, STORE)
        return dict(status=status, **read_state())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["status", "dry-run", "apply", "theme", "save", "delete", "refresh"])
    parser.add_argument("level", type=int, nargs="?")
    parser.add_argument("colors", nargs="*")
    parser.add_argument("--name", default="Favorite")
    args = parser.parse_args()
    try:
        result = execute(args.action, args.colors, args.level, args.name)
    except (OSError, ValueError):
        result = dict(status="error")
    print(json.dumps(result))
    raise SystemExit(result.get("status") not in (None, "sent", "saved", "idle") and args.action != "status")
