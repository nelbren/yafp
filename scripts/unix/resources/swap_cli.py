"""Interactive macOS diagnostics. Only a confirmed selection can request Quit."""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time

from swap import COLORS, physical_memory, read, sample

HERE = Path(__file__).resolve().parent
APPS = ("/usr/bin/osascript", "-l", "JavaScript", str(HERE / "apps.js"))
NA = "N/D"


def safe(text):
    return "".join(c if c.isprintable() else "?" for c in text)


def amount(value):
    if value is None:
        return NA
    for unit in ("B", "KiB", "MiB", "GiB", "TiB"):
        if abs(value) < 1024 or unit == "TiB":
            return f"{value:.2f} {unit}"
        value /= 1024


def frame(title, lines):
    width = shutil.get_terminal_size().columns
    env = os.environ.copy()
    if not sys.stdout.isatty():
        env["NO_COLOR"] = "1"
    renderer = HERE.parent / "preview/lib/frame.bash"
    script = 'IFS= read -r -d "" body || :; . "$1" && yafp_preview_frame "$body" "$2" fit-content "$3"'
    result = subprocess.run(["bash", "-c", script, "frame", str(renderer), str(width), " " + title],
                            env=env, input="\n".join(lines), stdout=subprocess.PIPE, text=True)
    if result.returncode == 0:
        output = result.stdout
        if env.get("NO_COLOR"):
            output = re.sub(r"\x1b\[[0-9;]*m", "", output)
        print(output, end="", flush=True)
    else:
        print(*lines, sep="\n")


def rate_text(value):
    return "<0.001" if 0 < value < .001 else f"{value:.3f}"


def rates(row):
    if None in (row["ins"], row["outs"], row["size"]):
        return NA
    if row["rates"] is None:
        return "medición pendiente"
    return " / ".join(map(rate_text, row["rates"])) + " MiB/s"


def interpretation(row):
    if row["pressure"] in ("advertencia", "crítica"):
        return "Presión elevada. Guarda tu trabajo y revisa yafp-swap-top."
    if row["active"] == 2:
        return "Intercambio sostenido. Revisa la tendencia y la presión."
    if row["active"]:
        return "Hay intercambio reciente. Un intervalo aislado no basta para alertar."
    if row["quiet"] == 2 and row["pressure"] == "normal":
        return "Presión normal e intercambio en cero. No se requiere intervención."
    if row["pressure"] is None:
        return "Presión N/D. La ocupación por sí sola no indica saturación."
    return "Usa --watch para confirmar la tendencia."


def paint(text, color):
    if not sys.stdout.isatty() or os.getenv("NO_COLOR"):
        return text
    return f"\033[{color}m{text}\033[0m"


def metric(icon, label, value, color, accent=None):
    if value == NA:
        color = 90
    return f"{paint(icon, accent or color)}  {label:<18}  {paint(value, color)}"


def diagnosis(row, title="yafp-swap"):
    pressure_color = COLORS[row["pressure"]]
    lines = [
        metric("", "RAM física", amount(row["ram"]), 96),
        metric("", "RAM comprimida", amount(row["compressed"]), 95),
        metric("", "SWAP usada", amount(row["used"]), 95),
        metric("", "SWAP total", amount(row["total"]), 96),
        metric("", "SWAP libre", amount(row["free"]), 92),
        metric("", "Presión", row["pressure"] or NA, pressure_color),
    ]
    for index, (icon, label, accent) in enumerate((
            ("", "Entrada a RAM", 96), ("", "Salida a SWAP", 95))):
        if row["rates"] is None:
            value, color = rates(row), 90
        else:
            rate = row["rates"][index]
            value = rate_text(rate) + " MiB/s"
            color = 92 if rate == 0 else 93 if row["active"] == 2 else accent
        lines.append(metric(icon, label, value, color, accent))

    if pressure_color in (91, 93):
        icon, color = "", pressure_color
    elif row["active"] == 2:
        icon, color = "", 93
    elif row["quiet"] == 2 and row["pressure"] == "normal":
        icon, color = "", 92
    elif row["rates"] is None and rates(row) != NA and row["pressure"]:
        icon, color = "", 90
    else:
        icon, color = "", 96 if row["active"] or row["pressure"] else 90
    lines.append(paint(f"{icon}  {interpretation(row)}", color))
    frame(title, lines)


def processes():
    # comm contains only the executable, even for processes with sensitive argv.
    rows = {}
    for line in read("/bin/ps", "-axww", "-o", "pid=,ppid=,uid=,rss=,comm=").splitlines():
        parts = line.split(None, 4)
        if len(parts) == 5 and all(p.isdecimal() for p in parts[:4]):
            pid, parent, uid, rss = map(int, parts[:4])
            if pid > 0:
                rows[pid] = (parent, uid, rss * 1024, parts[4])
    return rows


def ranking(rows, count):
    return sorted(rows, key=lambda pid: (-rows[pid][2], pid))[:count]


def resident_columns(rss, physical):
    amount_text = f"{amount(rss):>15}"
    if not physical:
        return f"{amount_text}   {NA:>7}"
    percent = 100 * rss / physical
    text = f"{amount_text}   {percent:6.2f}%"
    color = 91 if percent >= 8 else 93 if percent >= 3 else 92
    return paint(text, color)


def top(count):
    rows = processes()
    physical = physical_memory() if rows else None
    headings = (paint("    PID", 96), paint(" RAM residente", 95),
                paint(" % RAM", 95), paint(" Proceso", 97))
    lines = ["   ".join(headings)]
    for pid in ranking(rows, count):
        _, _, rss, exe = rows[pid]
        identifier = paint(f"{pid:8}", 96)
        name = paint(safe(Path(exe).name), 97)
        lines.append(f"{identifier}   {resident_columns(rss, physical)}   {name}")
    if not rows:
        lines.append(paint("  N/D · No se pudo leer la lista de procesos.", 93))
    lines.append(paint("  La RAM residente no mide la SWAP por proceso.", 96))
    frame("yafp-swap-top", lines)


def candidates(apps, rows, uid, current):
    ancestors = set()
    while current > 1:
        if current in ancestors or current not in rows:
            return []
        ancestors.add(current)
        current = rows[current][0]
    hosts = [a for a in apps if a["pid"] in ancestors]
    if not hosts or not uid:
        return []
    result = []
    for app in apps:
        pid, path = app["pid"], app["path"]
        if (pid not in rows or pid in ancestors or rows[pid][1] != uid
                or any(h["bundle"] == app["bundle"] or h["path"] == path for h in hosts)
                or not path.startswith(("/Applications/", str(Path.home() / "Applications") + "/"))
                or not path.endswith(".app") or ".app/" in path
                or not app["exe"].startswith(path + "/Contents/MacOS/")
                or rows[pid][3] != app["exe"]
                or any(safe(v) != v for v in (path, app["exe"], app["bundle"]))):
            continue
        rss = rows[pid][2]
        for child, (parent, owner, size, exe) in rows.items():
            if child != pid and owner == uid and exe.startswith(path + "/Contents/"):
                seen = {child}
                while parent in rows and parent not in seen and rows[parent][1] == uid:
                    if parent == pid:
                        rss += size
                        break
                    seen.add(parent)
                    parent = rows[parent][0]
        result.append((app, rss))
    return sorted(result, key=lambda pair: -pair[1])


def applications():
    try:
        apps = json.loads(read(*APPS))
    except ValueError:
        return []
    return candidates(apps, processes(), os.getuid(), os.getpid())


def request(app):
    if not any(row == app for row, _ in applications()):
        return "changed"
    identity = json.dumps(app, ensure_ascii=False, separators=(",", ":"))
    return read(*APPS, identity, str(os.getuid()))


def compare(before, after):
    lines = []
    for key, label in (("compressed", "Comprimida"), ("used", "SWAP usada"),
                       ("total", "SWAP total"), ("free", "SWAP libre")):
        a, b = before[key], after[key]
        change = NA if None in (a, b) else ("+" if b > a else "") + amount(b-a)
        icon = {"compressed": "", "used": "", "total": "", "free": ""}[key]
        tone = 90 if None in (a, b) or a == b else 96 if b < a else 95
        lines.append(f"{icon}  {label:12} {amount(a)} → {amount(b)} ({paint(change, tone)})")
    previous, current = (paint(r["pressure"] or NA, COLORS[r["pressure"]]) for r in (before, after))
    lines += [f"  Presión      {previous} → {current}",
              f"  Entrada/salida    {rates(before)} → {rates(after)}",
              paint("  Son cambios globales. No se pueden atribuir solo a la aplicación.", 96),
              paint("   La SWAP puede seguir ocupada.", 96)]
    frame("yafp-swap-clean · antes y después", lines)


def clean(directory, dry):
    before = sample(directory)
    diagnosis(before, "yafp-swap-clean")
    dry = dry or not (sys.stdin.isatty() and sys.stdout.isatty())
    if dry:
        print(paint("  Simulación · No se solicitará ningún cierre.", 96), flush=True)
    choices = applications()
    if not choices:
        print(paint("  Sin aplicaciones verificables. Comprueba permisos y terminal anfitriona.", 93))
        return
    lines = [paint("  Nº    RAM estimada      % RAM       PID    Aplicación", 95)]
    for i, (app, rss) in enumerate(choices, 1):
        number = paint(f"{i:4}", 93)
        pid = paint(f"{app['pid']:8}", 96)
        name = paint(Path(app["path"]).stem, 97)
        lines.append(f"{number}   {resident_columns(rss, before['ram'])}   {pid}   {name}")
    frame("Aplicaciones · RAM residente estimada", lines)
    if dry:
        return
    pick = input(paint("  Número de aplicación [Enter cancela] ", 96)).strip()
    if pick not in {str(i) for i in range(1, len(choices)+1)}:
        print(paint("  Cancelado.", 96))
        return
    app = choices[int(pick)-1][0]
    print(paint(f"  {app['path']} · {app['bundle']} · PID {app['pid']}", 97))
    print(paint("  Guarda los cambios pendientes. Revisa los diálogos de guardado.", 93))
    if input(paint("  ¿Solicitar la salida de esta aplicación? [s/N] ", 93)).strip().lower() != "s":
        print(paint("  Cancelado.", 96))
        return
    result = request(app)
    message, tone = {
        "changed": ("  Identidad o permisos sin verificar. Cierre omitido.", 93),
        "denied": ("  Solicitud rechazada. Comprueba los permisos.", 91),
        "closed": ("  La instancia salió.", 92),
        "pending": ("  Sigue abierta. Puede haber cancelado o estar esperando respuesta.", 93)
    }.get(result, ("  No se pudo verificar el resultado. Comprueba los permisos.", 93))
    print(paint(message, tone), flush=True)
    compare(before, sample(directory))


def main(command, directory, *args):
    parser = argparse.ArgumentParser(prog=command, allow_abbrev=False)
    if command == "yafp-swap-top":
        parser.add_argument("-n", default="10")
        count = parser.parse_args(args).n
        if not re.fullmatch(r"[0-9]+", count) or not count.strip("0"):
            parser.error("N debe ser un entero positivo")
        try:
            count = int(count)
        except ValueError:
            parser.error(paint("  Número demasiado grande", 96))
        top(count)
    elif command == "yafp-swap-clean":
        parser.add_argument("--dry-run", action="store_true")
        clean(Path(directory), parser.parse_args(args).dry_run)
    else:
        parser.add_argument("--watch", action="store_true")
        watch = parser.parse_args(args).watch
        while True:
            start = time.monotonic()
            diagnosis(sample(Path(directory)))
            if not watch:
                break
            time.sleep(max(0, 5 - (time.monotonic() - start)))


if __name__ == "__main__":
    try:
        main(*sys.argv[1:])
    except (KeyboardInterrupt, EOFError):
        print()
