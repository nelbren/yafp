"""Publish one private, atomic sample for both Antigravity groups."""
import datetime
import json
import os
import shutil
import signal
import subprocess
import sys
import time
from decimal import Decimal


def parse(payload, now):
    if payload.get("status") != "SUCCESS" or payload["command"]["name"] != "usage":
        return {}
    limits = {}
    for group in payload["command"]["data"]["groups"]:
        if not isinstance(group, dict) or not isinstance(group.get("buckets"), list):
            continue
        for bucket in group["buckets"]:
            if not isinstance(bucket, dict):
                continue
            key = bucket.get("id")
            if key not in ("gemini-5h", "gemini-weekly", "3p-5h", "3p-weekly"):
                continue
            fraction = bucket.get("remaining_fraction")
            if type(fraction) not in (int, Decimal) or not 0 <= fraction <= 1:
                continue
            reset = "-"
            try:
                stamp = datetime.datetime.fromisoformat(bucket["reset_time"].replace("Z", "+00:00"))
                if stamp.tzinfo and 0 < stamp.timestamp() <= 9999999999:
                    reset = str(max(0, int(stamp.timestamp()) - now))
            except (KeyError, ValueError, AttributeError, TypeError, OverflowError, OSError):
                pass
            limits[key] = (int(fraction * 100), reset)
    return limits


def collect():
    executable = shutil.which("agy")
    if not executable:
        return "missing-cli", {}
    with subprocess.Popen([executable, "usage", "--json"], stdin=subprocess.DEVNULL,
                          stdout=subprocess.PIPE, stderr=subprocess.DEVNULL) as process:
        try:
            output, _ = process.communicate(timeout=10)
        finally:
            if process.poll() is None:
                process.kill()
        if process.returncode:
            return "cli-error", {}
    limits = parse(json.loads(output, parse_float=Decimal), int(time.time()))
    return ("ok" if limits else "no-valid-limits"), limits


def cancel(*_):
    raise SystemExit(1)


def main(path, attempt):
    signal.signal(signal.SIGTERM, cancel)
    started = time.monotonic()
    try:
        state, limits = collect()
    except FileNotFoundError:
        state, limits = "missing-cli", {}
    except subprocess.TimeoutExpired:
        state, limits = "timeout", {}
    except (OSError, ValueError, KeyError, AttributeError, TypeError):
        state, limits = "invalid-response", {}
    elapsed = int((time.monotonic() - started) * 1000)
    with open(path + ".tmp", "w", encoding="ascii", newline="\n") as stream:
        print(state, elapsed, file=stream)
        for prefix in ("gemini", "3p"):
            windows = [limits.get(prefix + suffix, ("-", "-")) for suffix in ("-5h", "-weekly")]
            value, deadline = min(windows, key=lambda item: 101 if item[0] == "-" else item[0])
            if deadline != "-":
                deadline = max(0, int(attempt) + elapsed // 1000 + int(deadline))
            print(value, deadline, windows[0][0], windows[1][0], file=stream)
    os.replace(path + ".tmp", path)


if __name__ == "__main__":
    main(*sys.argv[1:])
