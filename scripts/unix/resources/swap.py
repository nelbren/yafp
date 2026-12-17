"""Read-only macOS samples shared by the existing worker and foreground commands."""
import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path

MIB = 1024 ** 2
PRESSURE = {"1": "normal", "2": "advertencia", "4": "crítica"}
COLORS = {None: 90, "normal": 92, "advertencia": 93, "crítica": 91}


def read(*args):
    try:
        return subprocess.check_output(args, stderr=subprocess.DEVNULL,
                                       env=dict(os.environ, LC_ALL="C"),
                                       text=True, errors="replace").strip()
    except (OSError, subprocess.CalledProcessError):
        return ""


def number(text, pattern):
    found = re.search(pattern, text, re.M)
    return int(found[1]) if found else None


def parse(vm, swap, physical, level):
    size = number(vm, r"page size of (\d+) bytes") or None
    result = dict(size=size, ram=physical, pressure=PRESSURE.get(level))
    for key, field in (("ins", "Swapins"), ("outs", "Swapouts"),
                       ("compressed", "Pages occupied by compressor"),
                       ("idle", "Pages free"), ("inactive", "Pages inactive"),
                       ("speculative", "Pages speculative")):
        result[key] = number(vm, rf"^{field}:\s*(\d+)\.?[ \t]*$")
    if size and result["compressed"] is not None:
        result["compressed"] *= size
    else:
        result["compressed"] = None
    unused = [result[key] for key in ("idle", "inactive", "speculative")]
    result["resident"] = None
    if physical and size and None not in unused and sum(unused)*size <= physical:
        result["resident"] = physical - sum(unused)*size
    for field in ("used", "total", "free"):
        value = re.search(rf"\b{field}\s*=\s*(\d+(?:\.\d+)?)\s*([KMGT]?)I?B?\b", swap, re.I)
        result[field] = (round(float(value[1]) * 1024 ** " KMGT".index(value[2].upper()))
                         if value else None)
    return result


def analyze(now, old):
    """Keep streaks only across comparable, consecutive observations."""
    now.update(rates=None, active=0, quiet=0, recovering=False)
    color = COLORS[now["pressure"]]
    try:
        elapsed = now["time"] - old["time"]
        wall = now["wall"] - old["wall"]
        if not (0.5 <= elapsed <= 120 and 0 < wall <= 120 and abs(wall-elapsed) < 2):
            raise ValueError
        if not now["size"] or now["size"] != old["size"]:
            raise ValueError
        delta = [now[k] - old[k] for k in ("ins", "outs")]
        if min(delta) < 0 or min(old["ins"], old["outs"]) < 0:
            raise ValueError
        now["rates"] = [d * now["size"] / MIB / elapsed for d in delta]
        key = "active" if any(delta) else "quiet"
        now[key] = min(2, old.get(key, 0) + 1)
        if color == 92 and now["active"] == 2:
            color = 93
        if color == 92 and old.get("color") in (91, 93) and not old.get("recovering"):
            color = 93
            now["recovering"] = True
    except (KeyError, TypeError, ValueError, OverflowError):
        pass
    now["color"] = color
    return now


def physical_memory():
    physical = number(read("/usr/sbin/sysctl", "-n", "hw.memsize"), r"^(\d+)$")
    if not physical:
        physical = number(read("/usr/bin/memory_pressure", "-Q"), r"The system has (\d+) ")
    return physical


def sample(directory, worker=False):
    swap = read("/usr/sbin/sysctl", "-n", "vm.swapusage")
    level = read("/usr/sbin/sysctl", "-n", "kern.memorystatus_vm_pressure_level")
    physical = physical_memory()
    vm = read("/usr/bin/vm_stat")
    now = parse(vm, swap, physical, level)
    now.update(time=time.monotonic(), wall=time.time())
    candidates = []
    for name in (["worker"] if worker else ["worker", "cli"]):
        try:
            previous = json.loads((directory / name).read_text())
            if isinstance(previous, dict) and isinstance(previous.get("time"), (float, int)):
                candidates.append(previous)
        except (OSError, ValueError):
            pass
    analyze(now, max(candidates, key=lambda row: row["time"], default={}))
    path = directory / ("worker" if worker else "cli")
    temporary = path.with_suffix(".tmp")
    try:
        temporary.write_text(json.dumps(now))
        temporary.replace(path)
    except OSError:
        pass
    return now


def worker_lines(row):
    def mib(key):
        return "-" if row[key] is None else str(round(row[key] / MIB))
    return f"{mib('resident')} {mib('ram')}\n{mib('used')} {mib('total')}\nmac{row['color']}"


if __name__ == "__main__":
    print(worker_lines(sample(Path(sys.argv[1]), worker=True)))
