#!/usr/bin/env python3
"""Run the checks listed in game/run_tests.sh concurrently and report exact counts.

run_tests.sh stays the single source of truth for WHAT runs. Each check gets its
own XDG data directory, so save-file tests cannot disturb each other or a real
player's save. A check fails on a non-zero exit, a timeout, or any engine
ERROR / SCRIPT ERROR line (Godot can print one and still exit 0).

usage: run_tests_parallel.py [-j N] [--only SUBSTRING] [--skip-import] [--logs DIR]
"""
import argparse, concurrent.futures, os, re, subprocess, sys, tempfile, time
from pathlib import Path

GAME = Path(__file__).resolve().parent.parent / "game"
BAD = re.compile(r"^(ERROR:|SCRIPT ERROR:)", re.M)


def commands():
    found = []
    for line in (GAME / "run_tests.sh").read_text().splitlines():
        line = line.split(" > ")[0].strip()
        match = re.match(r"godot --headless --path \. --script (\S+)$", line)
        if match:
            found.append((match[1], ["godot", "--headless", "--path", ".", "--script", match[1]]))
        elif line.startswith("python3 "):
            found.append((line.split()[1], line.split()))
    return found


def run(name, argv, logs, timeout):
    data = tempfile.mkdtemp(prefix="p6-test-")
    env = dict(os.environ, XDG_DATA_HOME=data)
    started = time.time()
    try:
        done = subprocess.run(argv, cwd=GAME, env=env, timeout=timeout, text=True,
                              errors="replace", stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        out, code = done.stdout, done.returncode
    except subprocess.TimeoutExpired as err:
        out = err.stdout or ""
        out = (out.decode(errors="replace") if isinstance(out, bytes) else out) + "\nTIMEOUT"
        code = 124
    (logs / (Path(name).stem + ".log")).write_text(out)
    return name, code == 0 and not BAD.search(out), code, time.time() - started, out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("-j", type=int, default=os.cpu_count() or 2)
    ap.add_argument("--only", default="")
    ap.add_argument("--skip-import", action="store_true")
    ap.add_argument("--timeout", type=int, default=300)
    ap.add_argument("--logs", default=tempfile.mkdtemp(prefix="p6-logs-"))
    args = ap.parse_args()
    logs = Path(args.logs)
    logs.mkdir(parents=True, exist_ok=True)
    if not args.skip_import:
        imported = subprocess.run(["godot", "--headless", "--editor", "--path", ".", "--quit"], cwd=GAME,
                                  text=True, errors="replace", stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        (logs / "_import.log").write_text(imported.stdout)
        if imported.returncode or BAD.search(imported.stdout):
            print("FAIL import"); print(imported.stdout[-3000:]); return 1
    todo = [c for c in commands() if args.only in c[0]]
    failed, started = [], time.time()
    with concurrent.futures.ThreadPoolExecutor(args.j) as pool:
        for future in concurrent.futures.as_completed([pool.submit(run, n, a, logs, args.timeout) for n, a in todo]):
            name, ok, code, seconds, out = future.result()
            if not ok:
                failed.append(name)
                lines = [l for l in out.splitlines() if re.search(r"ERROR|FAIL|TIMEOUT|Assert", l)]
                print(f"FAIL {name} exit={code} {seconds:.0f}s\n    " + "\n    ".join(lines[:8]))
    print(f"{len(todo) - len(failed)}/{len(todo)} test scripts passed in {time.time() - started:.0f}s; logs: {logs}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
