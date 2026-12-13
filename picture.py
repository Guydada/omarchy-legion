#!/usr/bin/env python3
"""Read and verify Y34wz-30 picture controls through ddcutil.
The video path works even when a KVM assigns USB lighting to another host.
Only a named, supported setting can be changed. Never switch inputs here.
"""
import argparse
import fcntl
import json
import os
import re
import subprocess

from legion import STATE, displays

# LenovoPictureSetting.swift in OpenDisplay-Lenovo supplies the game/HDR tables.
# Other options are restricted to modes advertised by this display.
SLIDERS = {"brightness":"10", "contrast":"12", "volume":"62",
           "red":"16", "green":"18", "blue":"1A"}
OPTIONS = {
    "game": {0:"off", 10:"standard", 1:"FPS 1", 2:"FPS 2", 3:"racing", 4:"RTS", 5:"game1", 6:"game2"},
    "hdr": {0:"off", 1:"automatic", 7:"gaming", 8:"movie", 9:"photo"},
    "dynamic": {0:"off", 1:"on"},
    "temperature": {1:"sRGB", 5:"warm", 6:"neutral", 8:"cool", 11:"custom", 15:"DCI-P3"},
    "scaling": {2:"fullScreen", 5:"original"},
}
CODES = {**SLIDERS, "game":"F9", "hdr":"EF", "dynamic":"EA",
         "temperature":"14", "scaling":"86", "input":"60", "overdrive":"E0"}
TARGET = ("--mfg", "LEN", "--model", "Y34wz-30")


def ddc(*args):
    proc = subprocess.run(["ddcutil", "--skip-ddc-checks", *args],
                          capture_output=True, text=True, timeout=5,
                          env={**os.environ, "LC_ALL":"C"})
    if proc.returncode and "getvcp" not in args:
        raise OSError("ddcutil")
    return proc.stdout


def bound():
    connectors = displays()
    if len(connectors) != 1:
        return False
    # Verify the DDC EDID independently. Reject duplicates before selecting by
    # model, so reconnecting on a new I2C bus never reuses a stale bus number.
    # A non-indented header (including "Invalid display") ends this device.
    blocks = re.findall(r"(?m)^Display [0-9]+[ \t]*\n((?:[ \t]+.*(?:\n|$))*)", ddc("detect"))
    matches = [b for b in blocks if re.search(r"(?m)^\s*Model:\s+Y34wz-30\s*$", b)]
    if len(matches) != 1:
        return False
    block = matches[0]
    return all(re.search(pattern, block, re.M) for pattern in (
        r"^\s*Mfg id:\s+LEN\b", r"^\s*Product code:\s+26544\s+\(0x67[bB]0\)",
        r"^\s*DRM[_ ]connector:\s+" + re.escape(connectors[0].name) + r"\s*$"))


def read(*names):
    raw = ddc(*TARGET, "getvcp", *(CODES[n] for n in names), "--brief")
    keys = {CODES[n]: n for n in names}
    result = {}
    for line in raw.splitlines():
        parts = line.split()
        if len(parts) < 4 or parts[0] != "VCP" or parts[1] not in keys:
            continue
        key = keys[parts[1]]
        if key in SLIDERS:
            if len(parts) == 5 and parts[2] == "C" and parts[4] == "100" and parts[3].isdigit():
                if 0 <= int(parts[3]) <= 100:
                    result[key] = int(parts[3])
        elif ((parts[2] == "CNC" and len(parts) == 7 and parts[5] == "x00")
              or (parts[2] == "SNC" and len(parts) == 4)):
            if re.fullmatch("x[0-9a-fA-F]{2}", parts[-1]):
                result[key] = int(parts[-1][1:], 16)
    return result


def control(key=None, value=None, *, live=False, check=None):
    if not bound():
        return dict(status="unbound")
    if key is not None:
        allowed = range(101) if key in SLIDERS else OPTIONS.get(key, {})
        if type(value) is not int or value not in allowed:
            return dict(status="unavailable")
        if live:
            # The panel verifies the final value after movement stops.
            ddc(*TARGET, "--noverify", "setvcp", CODES[key], str(value))
            return dict(status="sent")
        current = read(key).get(key)
        if current not in allowed:
            return dict(status="unavailable")
        if current != value:
            ddc(*TARGET, "--verify", "setvcp", CODES[key], str(value))
    values = read(*(check or CODES))
    status = "ok" if values else "unavailable"
    if key is not None and values.get(key) != value:
        status = "mismatch"
    return dict(status=status, values=values, options=OPTIONS)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--live", action="store_true")
    mode.add_argument("--read", nargs="+", choices=SLIDERS)
    parser.add_argument("key", nargs="?", choices=[*SLIDERS, *OPTIONS])
    parser.add_argument("value", nargs="?", type=int)
    args = parser.parse_args()
    if (args.key is None) != (args.value is None) or (args.live and not args.key) or (args.read and args.key):
        parser.error("select either a read or one setting and value")
    try:
        folder = STATE / "omarchy-legion"
        folder.mkdir(parents=True, exist_ok=True)
        with (folder / "picture.lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            response = control(args.key, args.value, live=args.live, check=args.read)
    except FileNotFoundError:
        response = dict(status="missing")
    except (OSError, subprocess.TimeoutExpired):
        response = dict(status="ddcError")
    print(json.dumps(response))
    raise SystemExit(response["status"] not in ("ok", "sent"))
